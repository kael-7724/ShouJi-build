import XCTest

final class JourneyTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = true; app = XCUIApplication() }
    private func shot(_ name: String) { let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); picture.name = name; picture.lifetime = .keepAlways; add(picture) }
    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }
    private func type(_ text: String) {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 5) { let button = app.buttons.matching(NSPredicate(format: "label IN {'搜索', 'Search'}")).firstMatch; if button.exists { button.tap(); pause(0.8) } }
        XCTAssertTrue(field.waitForExistence(timeout: 8), "没有搜索框"); field.tap(); pause(0.6)
        let clear = field.buttons.firstMatch; if clear.exists { clear.tap(); pause(0.4) }
        field.typeText(text); pause(1.2)
    }
    private func open(_ word: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6), "搜索结果里没有 \(word)"); row.tap(); pause(1.2)
        XCTAssertTrue(app.staticTexts["word"].firstMatch.waitForExistence(timeout: 5), "没有打开 \(word)")
    }
    private func back() { app.navigationBars.buttons.firstMatch.tap(); pause(1) }

    func testJourney() {
        app.launch(); XCTAssertTrue(app.buttons["必考词"].waitForExistence(timeout: 20), "首页没有出来"); pause(1); shot("01-home")
        type("mak"); shot("02-search"); open("make"); shot("03-word"); app.buttons["朗读"].firstMatch.tap(); app.swipeUp(); pause(1); shot("04-word-phrases"); back()
        type("took place"); shot("05-phrase"); type("放弃"); shot("06-chinese"); type("recieve"); shot("07-near"); type("zzqx"); shot("08-none")
        type("normalis"); open("normalization"); shot("09-long"); back()
        type("gene"); open("gene,"); shot("10-two-lists"); back()
        type("ferry"); open("ferry"); shot("11-added"); back()
        app.terminate(); app.launch(); XCTAssertTrue(app.staticTexts["最近查过"].waitForExistence(timeout: 15), "没有最近查过"); pause(1); shot("12-recent")
        app.buttons["基础词"].tap(); pause(0.8); shot("13-basic")
        app.buttons["基础词 Unit 1，75 词"].tap(); pause(1); shot("14-unit")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'march'")).firstMatch.tap(); pause(1); shot("15-pager")
        let first = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '/ 75'")).firstMatch.label
        app.swipeLeft(); pause(1.2); shot("16-swiped")
        XCTAssertNotEqual(first, app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '/ 75'")).firstMatch.label, "左右滑没有换词")
    }
}
