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

    private func start(_ word: String? = nil) { app.launch(); XCTAssertTrue(app.buttons["必考词"].waitForExistence(timeout: 30), "首页没有出来"); pause(1); if let word { type(word) } }

    func test1Search() { start(); shot("01-home"); type("mak"); shot("02-search"); open("make"); shot("03-word"); app.buttons["朗读"].firstMatch.tap(); let asked = Date(); XCTAssertTrue(app.staticTexts["word"].firstMatch.exists); print("TEST-NOTE after speaking the screen answered in", Date().timeIntervalSince(asked)); app.swipeUp(); pause(1); shot("04-word-phrases"); back(); shot("04-back") }
    func test2Phrase() { start("took place"); shot("05-phrase") }
    func test3Chinese() { start("放弃"); shot("06-chinese") }
    func test4Near() { start("recieve"); shot("07-near") }
    func test5None() { start("zzqx"); shot("08-none") }
    func test6Long() { start("normalis"); open("normalization"); shot("09-long") }
    func test7TwoLists() { start("gene"); open("gene"); shot("10-two-lists") }
    func test8Added() { start("ferry"); open("ferry"); shot("11-added") }
    func test9Browse() {
        start(); XCTAssertTrue(app.staticTexts["最近查过"].exists, "没有最近查过"); shot("12-recent")
        app.buttons["基础词"].tap(); pause(0.8); shot("13-basic")
        app.buttons["基础词 Unit 1，75 词"].tap(); pause(1); shot("14-unit")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'nearly'")).firstMatch.tap(); pause(1.5); shot("15-pager")
        let place = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '/ 75'")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 5), "没有显示第几个词"); let first = place.label
        app.swipeLeft(); pause(1.5); shot("16-swiped"); app.swipeUp(); pause(0.8); shot("16-swiped-up");  XCTAssertNotEqual(first, place.label, "左右滑没有换词")
        back(); shot("17-back")
    }
}
