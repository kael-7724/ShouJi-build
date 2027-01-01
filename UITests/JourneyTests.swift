import XCTest

final class JourneyTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = true; app = XCUIApplication(); app.launchArguments = ["-last", ""] }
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
        app.buttons["\(word)，打开词条"].tap(); pause(1.2); shot("40-pick-opened"); XCTAssertTrue(app.staticTexts["word"].firstMatch.exists, "选意思时点单词没有打开词条"); back(); XCTAssertTrue(app.buttons["选好了"].exists, "回来以后不在选意思了")
        let chips = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + " ")); let picked = chips.element(boundBy: 0).label.replacingOccurrences(of: word + " ", with: "")
        chips.element(boundBy: 0).tap(); pause(0.5); shot("41-picked")
        app.buttons["自己写 \(word)"].tap(); pause(0.8); app.textFields["own"].typeText("自己写的"); pause(0.5); shot("42-own"); app.buttons["写好了"].tap(); pause(0.6); shot("43-own-kept")
        app.buttons["自己写 \(word)"].tap(); pause(0.8); app.textFields["own"].typeText("再写一个"); app.buttons["写好了"].tap(); pause(0.6); shot("43-own-two")
        app.buttons["\(word) 再写一个"].tap(); pause(0.8); app.textFields["own"].typeText("改"); app.buttons["写好了"].tap(); pause(0.6); XCTAssertTrue(app.buttons["\(word) 再写一个改"].exists, "自己写的改不了")
        app.buttons["选好了"].tap(); pause(1); shot("44-after-pick")
        let row = rows("label BEGINSWITH '\(word)，'"); print("TEST-NOTE picked", picked, "→", row.label); XCTAssertTrue(row.label.hasSuffix(picked + "；自己写的；再写一个改"), "单词表没有只显示选的意思：\(row.label)")
        app.terminate(); app.launch(); study(); XCTAssertTrue(rows("label BEGINSWITH '\(word)，'").label.hasSuffix("再写一个改"), "重开后选的意思丢了")
    }
    func testD_Roots() {
        start(); app.buttons["词根"].tap(); pause(0.8); shot("50-roots"); app.buttons["盖住中文"].tap(); pause(0.6); shot("50-roots-covered"); let tile = app.buttons.matching(NSPredicate(format: "label ENDSWITH '中文盖住了'")), covered = tile.count; tile.firstMatch.tap(); pause(0.5); XCTAssertLessThan(tile.count, covered, "点一下没有露出词根的意思"); app.buttons["盖住中文"].tap(); pause(0.4); app.buttons["前缀"].tap(); pause(0.6); shot("51-prefixes"); app.buttons["后缀"].tap(); pause(0.6); shot("52-suffixes")
        app.buttons["词根"].tap(); pause(0.6)
        let first = app.buttons.matching(NSPredicate(format: "label MATCHES '.*，.*，[0-9]+ 词'")).firstMatch; first.tap(); pause(1); shot("53-root-words")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)).tap(); pause(1.2); shot("54-word-parts"); app.swipeUp(); pause(0.6); shot("55-word-parts-down")
        XCTAssertTrue(app.staticTexts["词根词缀"].firstMatch.exists, "词条里没有词根词缀")
        back(); back(); app.buttons["必考词"].tap(); pause(0.4)
    }

    /// Hiding on the browsing pages, the core meanings and the examples.
    func testE_Cover() {
        start(); app.buttons["必考词"].tap(); pause(0.6); app.buttons["必考词 Unit 1，67 词"].exists ? app.buttons["必考词 Unit 1，67 词"].tap() : app.buttons.matching(NSPredicate(format: "label BEGINSWITH '必考词 Unit 1，'")).firstMatch.tap(); pause(1)
        app.buttons["盖住中文"].tap(); pause(0.6); shot("60-unit-chinese-covered"); let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'make'")).firstMatch; print("TEST-NOTE covered row", row.label); XCTAssertFalse(row.label.contains("位文，字"), "中文没有盖住")
        row.tap(); pause(0.5); shot("61-unit-peek"); XCTAssertFalse(app.staticTexts["word"].exists, "盖住时点一下应该是露出来，不是打开")
        app.buttons["盖住英文"].tap(); pause(0.6); shot("62-unit-english-covered"); app.buttons["盖住英文"].tap(); pause(0.4)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'make'")).firstMatch.tap(); pause(1.5); shot("63-word"); XCTAssertTrue(app.descendants(matching: .any)["core"].firstMatch.exists, "没有核心义")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '2016 英语二'")).firstMatch.exists, "没有例句")
        app.buttons["盖住中文"].firstMatch.tap(); pause(0.6); shot("64-word-chinese-covered"); app.buttons["盖住英文"].firstMatch.tap(); pause(0.6); shot("65-word-english-covered"); app.buttons["盖住英文"].firstMatch.tap(); pause(0.4); back(); back()
        study(); shot("66-sheet-untouched"); XCTAssertFalse(rows("label ENDSWITH '意思盖住了'").exists, "单词表也被盖住了")
    }
    private func hidden() -> XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label ENDSWITH '意思盖住了'")) }
    /// The chip, not the button at the end of the sheet that is called the same.
    private func batch(_ name: String) { app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch.tap() }
    private var place: String { app.staticTexts["place"].label }
    /// The sides of the sheet, what stays uncovered, and the place kept: over a page change, a trip home and a restart.
    func testG_Places() {
        start(); study(); app.buttons["盖住意思"].tap(); pause(0.6)
        let word = hidden().element(boundBy: 1).label.replacingOccurrences(of: "，意思盖住了", with: ""); hidden().element(boundBy: 1).tap(); pause(0.5)
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT label ENDSWITH '意思盖住了'", word + "，")).firstMatch; XCTAssertTrue(open.exists, "没有翻开 \(word)")
        for name in ["单词放右边", "标记放右边"] { app.buttons["更多"].tap(); pause(0.8); if name == "单词放右边" { shot("80-menu") }; app.buttons[name].tap(); pause(0.8) }
        shot("81-sides"); XCTAssertGreaterThan(marks()[0].frame.minX, open.frame.minX + 100, "标记没有到右边")
        back(); study(); XCTAssertTrue(open.exists, "回主页再进来，翻开的又盖住了"); shot("82-home-and-back")
        app.swipeUp(); app.swipeUp(); pause(1.5); let left = place; XCTAssertNotEqual(left, "1 / 100")
        batch("第二批"); pause(0.8); XCTAssertEqual(place, "1 / 100"); app.swipeUp(); pause(1.2); let second = place
        app.buttons["第一批"].tap(); pause(0.8); XCTAssertEqual(place, left, "换批回来位置丢了"); batch("第二批"); pause(0.8); XCTAssertEqual(place, second, "第二批的位置丢了"); app.buttons["第一批"].tap(); pause(0.8)
        back(); study(); XCTAssertEqual(place, left, "回主页再进来位置丢了"); shot("83-place"); pause(1)
        // Closed for good: it opens on the sheet again, where it was.
        app.terminate(); app.launchArguments = []; app.launch(); XCTAssertTrue(app.buttons["盖住意思"].waitForExistence(timeout: 30), "重开后没有回到单词表"); pause(1); shot("84-reopened"); XCTAssertEqual(place, left, "重开后位置丢了")
        app.buttons["第一批"].tap(); pause(0.8); XCTAssertEqual(place, "1 / 100", "再点一下这一批应该回到开头"); XCTAssertTrue(open.exists, "重开后翻开的又盖住了"); shot("85-still-uncovered")
        app.buttons["盖住意思"].tap(); pause(0.5); app.buttons["盖住意思"].tap(); pause(0.5); XCTAssertFalse(open.exists, "重新盖住应该全部盖上")
        app.buttons["盖住意思"].tap(); back(); app.buttons["基础词"].tap(); pause(0.6); app.buttons["基础词 Unit 2，72 词"].tap(); pause(1); app.buttons["盖住中文"].tap(); pause(0.5)
        app.swipeUp(); app.swipeUp(); pause(1.2); let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '添加 ' OR label ENDSWITH ' 已在单词表'")); func first() -> String { let bar = app.navigationBars.firstMatch.frame.maxY; return rows.allElementsBoundByIndex.first { $0.frame.minY > bar }?.label ?? "" }; let there = first(); shot("86-unit-left"); back(); pause(0.3); app.buttons["基础词 Unit 2，72 词"].tap(); pause(1); shot("87-unit-again"); let again = first(); print("TEST-NOTE unit place", there, again); XCTAssertFalse(again.hasPrefix("office "), "单元里的位置丢了"); let all = rows.allElementsBoundByIndex.map(\.label); XCTAssertLessThanOrEqual(abs((all.firstIndex(of: there) ?? 99) - (all.firstIndex(of: again) ?? -99)), 1, "单元里的位置差太多")
    }
    /// One word at a time.
    func testH_Cards() {
        start(); study(); app.buttons["卡片"].tap(); pause(1); shot("90-card"); let card = app.buttons["card"], passed = app.staticTexts["passed"]
        XCTAssertEqual(passed.label, "0 / 100"); let first = card.label; card.tap(); pause(0.5); shot("91-turned"); XCTAssertTrue(card.label.hasPrefix(first + "，"), "没有显示意思"); card.tap(); pause(0.8); XCTAssertEqual(passed.label, "1 / 100"); XCTAssertNotEqual(card.label, first)
        let lost = card.label; card.swipeRight(velocity: .fast); pause(0.9); shot("92-forgotten"); XCTAssertEqual(passed.label, "1 / 100", "滑走不算过关"); XCTAssertNotEqual(card.label, lost)
        for _ in 0..<4 { XCTAssertNotEqual(card.label, lost, "回来得太早"); card.tap(); pause(0.4); card.tap(); pause(0.7) }; XCTAssertEqual(card.label, lost, "忘了的词没有再出现"); XCTAssertEqual(passed.label, "5 / 100")
        card.swipeLeft(velocity: .fast); pause(0.9); XCTAssertNotEqual(card.label, lost, "往左滑没有用"); app.buttons["撤回"].tap(); pause(0.6); XCTAssertEqual(card.label, lost, "撤回没有用")
        app.buttons["打开词条"].tap(); pause(1); XCTAssertTrue(app.staticTexts["word"].firstMatch.exists, "没有打开词条"); shot("93-entry"); back(); XCTAssertEqual(card.label, lost)
        // The movements off: the same card, printed.
        app.buttons["动效"].tap(); pause(0.8); shot("93-printed"); XCTAssertEqual(card.label, lost); card.tap(); pause(0.5); shot("93-printed-turned"); XCTAssertTrue(card.label.hasPrefix(lost + "，")); card.swipeLeft(velocity: .fast); pause(0.9); shot("93-printed-next"); XCTAssertNotEqual(card.label, lost, "关掉动效后滑动没有用"); app.buttons["撤回"].tap(); pause(0.6); XCTAssertTrue(card.label.hasPrefix(lost + "，"), "关掉动效后撤回没有用")
        app.buttons["动效"].tap(); pause(2); shot("93-dancing-again"); app.buttons["重置"].tap(); pause(0.8); app.buttons.matching(identifier: "重置").allElementsBoundByIndex.last!.tap(); pause(1.5); for _ in 0..<5 { card.tap(); pause(0.3); card.tap(); pause(0.5) }; shot("93-streak"); XCTAssertEqual(passed.label, "5 / 100")
        card.tap(); pause(0.6); let now = card.label; app.terminate(); app.launch(); study(); app.buttons["卡片"].tap(); pause(1); shot("94-reopened"); XCTAssertEqual(passed.label, "5 / 100", "重开后进度丢了"); XCTAssertEqual(card.label, now, "重开后不是同一张")
        app.buttons["重置"].tap(); pause(0.8); shot("95-reset"); app.buttons.matching(identifier: "重置").allElementsBoundByIndex.last!.tap(); pause(0.8); XCTAssertEqual(passed.label, "0 / 100"); app.buttons["关闭"].tap(); pause(1); back()
        app.buttons["词根"].tap(); pause(0.6); app.buttons.matching(NSPredicate(format: "label MATCHES '.*，.*，[0-9]+ 词'")).firstMatch.tap(); pause(1); shot("96-root"); app.buttons["卡片"].tap(); pause(1); card.tap(); pause(0.5); shot("97-root-card"); app.buttons["关闭"].tap(); pause(0.8); back()
        // A short list to the very end.
        let small = app.buttons.matching(NSPredicate(format: "label ENDSWITH '，3 词' OR label ENDSWITH '，4 词' OR label ENDSWITH '，5 词'")).firstMatch; for _ in 0..<12 where !small.isHittable { app.swipeUp() }; small.tap(); pause(1); app.buttons["卡片"].tap(); pause(1)
        for _ in 0..<5 where card.exists { card.tap(); pause(0.4); card.tap(); pause(0.8) }; shot("98-all-passed"); XCTAssertTrue(app.staticTexts["全部过关"].exists, "没有全部过关"); app.buttons["再来一遍"].tap(); pause(0.8); XCTAssertTrue(card.exists, "没有重新开始")
    }
    /// Signing in and syncing, against sites played on the device.
    func testF_Sync() {
        app.launchArguments += ["-pretend"]; start(); app.buttons["登录同步"].tap(); pause(1); shot("70-account")
        let name = app.textFields["手迹账号"], password = app.secureTextFields["密码"]; name.tap(); name.typeText("nobody"); password.tap(); password.typeText("wrong"); app.buttons["sign in"].tap()
        XCTAssertTrue(app.staticTexts["账号或密码不对。"].waitForExistence(timeout: 20), "密码不对没有说"); shot("71-wrong")
        name.tap(); name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "kael"); password.tap(); password.typeText("right"); app.buttons["sign in"].tap()
        let done = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '已同步'")).firstMatch; XCTAssertTrue(done.waitForExistence(timeout: 20), "没有同步"); pause(0.5); shot("72-synced")
        app.buttons["关闭"].tap(); pause(1); study(); shot("73-from-tablet"); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '取消标记'")).firstMatch.exists, "平板上标记的词没有同步过来")
        marks()[1].tap(); pause(3); back(); app.buttons["账号"].tap(); XCTAssertTrue(done.waitForExistence(timeout: 15), "标记以后没有同步"); shot("74-after-mark")
    }
}
