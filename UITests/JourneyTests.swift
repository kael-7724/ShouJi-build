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

    private func study() { let entry = app.buttons["study"]; XCTAssertTrue(entry.waitForExistence(timeout: 10), "首页没有背单词"); entry.tap(); XCTAssertTrue(app.buttons["盖住意思"].waitForExistence(timeout: 10), "没有打开单词表"); pause(1) }
    private func marks() -> [XCUIElement] { app.buttons.matching(NSPredicate(format: "label BEGINSWITH '标记忘了'")).allElementsBoundByIndex }
    private func rows(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: text)).firstMatch }

    func testA_Study() {
        start(); study(); shot("20-sheet")
        let first = marks()[0].label; marks()[0].tap(); pause(0.4); marks()[1].tap(); pause(0.4); marks()[2].tap(); pause(0.6); shot("21-marked")
        XCTAssertTrue(app.buttons["忘了的词，3 个"].exists, "忘了的数目不对")
        app.buttons["盖住意思"].tap(); pause(0.6); shot("22-meaning-covered")
        let covered = rows("label ENDSWITH '意思盖住了'"), before = app.buttons.matching(NSPredicate(format: "label ENDSWITH '意思盖住了'")).count
        covered.tap(); pause(0.5); shot("23-peek"); XCTAssertLessThan(app.buttons.matching(NSPredicate(format: "label ENDSWITH '意思盖住了'")).count, before, "点一下没有露出意思")
        app.buttons["盖住单词"].tap(); pause(0.6); shot("24-word-covered"); XCTAssertTrue(rows("label BEGINSWITH '单词盖住了'").exists, "没有盖住单词")
        app.buttons["盖住单词"].tap(); pause(0.5)
        app.buttons["忘了的词，3 个"].tap(); pause(0.8); shot("25-forgotten"); XCTAssertEqual(app.staticTexts["place"].label, "1 / 3")
        app.buttons["第二批"].tap(); pause(0.8); shot("26-second"); XCTAssertEqual(app.staticTexts["place"].label, "1 / 100")
        app.buttons["第一批"].tap(); pause(0.6)
        app.buttons["打乱全部单词"].tap(); pause(1); shot("27-shuffled"); XCTAssertNotEqual(first, marks()[0].label, "没有打乱"); XCTAssertTrue(app.buttons["忘了的词，3 个"].exists, "打乱后标记丢了")
        app.swipeUp(); app.swipeUp(); pause(1); shot("28-scrolled"); let place = app.staticTexts["place"].label; print("TEST-NOTE place", place); XCTAssertNotEqual(place, "1 / 100", "位置没有跟着变")
        app.terminate(); app.launch(); study(); pause(0.5); shot("29-resumed"); print("TEST-NOTE resumed", app.staticTexts["place"].label); XCTAssertNotEqual(app.staticTexts["place"].label, "1 / 100", "没有回到上次的位置"); XCTAssertTrue(app.buttons["忘了的词，3 个"].exists, "重开后标记丢了")
        let stay = app.staticTexts["place"].label
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap(); pause(1.2); shot("30-open-word"); XCTAssertTrue(app.staticTexts["word"].firstMatch.exists, "点单词没有打开词条"); back()
        XCTAssertEqual(app.staticTexts["place"].label, stay, "从词条回来位置丢了")
    }
    func testB_Add() {
        start(); app.buttons["基础词"].tap(); pause(0.8); app.buttons["基础词 Unit 2，72 词"].tap(); pause(1); shot("31-unit")
        let plus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '添加 '")).firstMatch, word = plus.label.replacingOccurrences(of: "添加 ", with: ""); plus.tap(); pause(0.7); shot("32-added-one")
        XCTAssertTrue(app.buttons["\(word) 已在单词表"].exists, "没有加进去")
        app.buttons["全部添加"].tap(); pause(1); shot("33-add-all"); app.buttons.matching(NSPredicate(format: "label BEGINSWITH '添加 71'")).firstMatch.tap(); pause(1); shot("34-all-added"); XCTAssertFalse(app.buttons["全部添加"].isEnabled, "加完后应该变灰"); back()
        study(); app.buttons["添加单词"].tap(); pause(1); shot("35-import")
        let box = app.textViews["import"]; box.tap(); pause(0.5)
        box.typeText("1. abandon 放弃\n2. take place\nrelieve, zzzz, make\nWe received a service down there"); pause(1.5); shot("36-import-read"); app.swipeUp(); pause(0.8); shot("37-import-down")
        app.buttons["confirm"].tap(); pause(1.5); shot("38-after-import")
    }

    func testC_Pick() {
        start(); study(); app.buttons["第一批"].tap(); pause(0.6)
        let word = marks()[0].label.replacingOccurrences(of: "标记忘了 ", with: "").replacingOccurrences(of: "取消标记 ", with: "")
        app.buttons["选意思"].tap(); pause(1); shot("40-pick")
        let chips = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + " ")); let picked = chips.element(boundBy: 1).label.replacingOccurrences(of: word + " ", with: "")
        chips.element(boundBy: 1).tap(); pause(0.5); shot("41-picked")
        app.buttons["自己写 \(word)"].tap(); pause(0.8); app.textFields["own"].typeText("自己写的"); pause(0.5); shot("42-own"); app.buttons["写好了"].tap(); pause(0.6); shot("43-own-kept")
        app.buttons["选好了"].tap(); pause(1); shot("44-after-pick")
        let row = rows("label BEGINSWITH '\(word)，'"); print("TEST-NOTE picked", picked, "→", row.label); XCTAssertTrue(row.label.hasSuffix(picked + "；自己写的"), "单词表没有只显示选的意思：\(row.label)")
        app.terminate(); app.launch(); study(); XCTAssertTrue(rows("label BEGINSWITH '\(word)，'").label.hasSuffix("自己写的"), "重开后选的意思丢了")
    }
    func testD_Roots() {
        start(); app.buttons["词根"].tap(); pause(0.8); shot("50-roots"); app.buttons["前缀"].tap(); pause(0.6); shot("51-prefixes"); app.buttons["后缀"].tap(); pause(0.6); shot("52-suffixes")
        app.buttons["词根"].tap(); pause(0.6)
        let first = app.buttons.matching(NSPredicate(format: "label MATCHES '.*，.*，[0-9]+ 词'")).firstMatch; first.tap(); pause(1); shot("53-root-words")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)).tap(); pause(1.2); shot("54-word-parts"); app.swipeUp(); pause(0.6); shot("55-word-parts-down")
        XCTAssertTrue(app.staticTexts["词根词缀"].firstMatch.exists, "词条里没有词根词缀")
        back(); back(); app.buttons["必考词"].tap(); pause(0.4)
    }
}
