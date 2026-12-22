import XCTest

/// 在手写板上从上往下划一长笔，笔画不能被面板的下拉手势打断
final class PadTests: XCTestCase {
    func testDownwardStrokeIsNotInterrupted() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "pad", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let pad = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "手写区")).firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 30))
        sleep(2)
        app.buttons["全部擦掉"].tap()
        let top = pad.frame.minY
        for (i, x) in [0.3, 0.5, 0.7].enumerated() {
            let a = pad.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.08)), b = pad.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.92))
            a.press(forDuration: 0.02, thenDragTo: b, withVelocity: i == 1 ? .fast : .default, thenHoldForDuration: 0.05)
            usleep(700_000)
            let v = (pad.value as? String) ?? ""
            print("PADTEST stroke \(i) value=\(v) top=\(pad.frame.minY - top)")
            let n = v.split(separator: " ").compactMap { Double($0) }
            XCTAssertEqual(n.first ?? 0, Double(i + 1), "少了一笔：\(v)")
            // 划了手写区高度的 84%，单位换成 em 大约 0.92
            XCTAssertGreaterThan(n.last ?? 0, 0.8, "这一笔没写完就断了：\(v)")
        }
        let s = XCTAttachment(screenshot: app.screenshot()); s.lifetime = .keepAlways; add(s)
    }

    /// 字库里点“接着写”，直接从文稿里没写过的字开始
    func testContinueStartsWithDraftCharacters() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "glyphs", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let go = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "接着写")).firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 30))
        let n = Int(go.label.filter(\.isNumber)) ?? 0
        XCTAssertTrue(app.staticTexts["文稿里要用的"].exists); XCTAssertTrue(app.staticTexts["还差 \(n) 个"].exists, "按钮上的数和清单对不上")
        go.tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier ENDSWITH %@", "1/\(n)")).firstMatch.waitForExistence(timeout: 10), "没有从文稿里的字开始")
        print("PADTEST continue \(n)")
    }

    /// 编辑页点标题改名，回到首页名字还在；清空用回第一行
    func testRename() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "read", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        func rename(_ old: String, _ new: String) {
            let t = app.navigationBars.buttons[old]
            XCTAssertTrue(t.waitForExistence(timeout: 30), "没有标题 \(old)"); t.tap()
            let f = app.alerts.textFields.firstMatch
            XCTAssertTrue(f.waitForExistence(timeout: 10)); f.tap()
            f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + new)
            app.alerts.buttons["好"].tap()
        }
        rename("手迹", "Chapter 3")
        XCTAssertTrue(app.navigationBars.buttons["Chapter 3"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Chapter 3")).firstMatch.waitForExistence(timeout: 10) || app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Chapter 3")).firstMatch.exists, "首页没有新名字")
        app.terminate(); app.launch()
        rename("Chapter 3", "")
        XCTAssertTrue(app.navigationBars.buttons["手迹"].waitForExistence(timeout: 10), "没有用回第一行")
        print("PADTEST rename ok")
    }

    /// 普通模式写一个字时，“下一个字”按字库顺序换过去
    func testNextCharacter() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "glyphs", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let q = app.searchFields.firstMatch
        XCTAssertTrue(q.waitForExistence(timeout: 30)); q.tap(); q.typeText("(")
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "(")).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10)); cell.tap()
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "下一个字：")).firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10), "没有“下一个字”")
        let next = String(b.label.dropFirst(5)); b.tap()
        XCTAssertTrue(app.navigationBars[next].waitForExistence(timeout: 5), "没有换到 \(next)")
        XCTAssertNotEqual(b.label, "下一个字：" + next)
        let s = XCTAttachment(screenshot: app.screenshot()); s.lifetime = .keepAlways; add(s)
        print("PADTEST next \(next) then \(b.label)")
    }
}
