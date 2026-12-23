import XCTest

/// 名字排在 PadTests 后面：这里会改掉第一篇文稿。改版面：写字、捏合放大、擦、选中拖动、撤销；还有画图面板
final class SheetTests: XCTestCase {
    private func launch(_ s: String) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-screen", s, "-AppleLanguages", "(zh-Hans)"]; app.launch(); return app
    }
    private func shot(_ app: XCUIApplication, _ n: String) { let s = XCTAttachment(screenshot: app.screenshot()); s.name = n; s.lifetime = .keepAlways; add(s) }
    private func numbers(_ e: XCUIElement) -> [String: Int] {
        let w = ((e.value as? String) ?? "").split(separator: " ").map(String.init)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: w.count - 1, by: 2).map { (w[$0], Int(w[$0 + 1]) ?? -1) })
    }

    func testArrange() {
        let app = launch("figures")
        let b = app.buttons["改版面"]
        XCTAssertTrue(b.waitForExistence(timeout: 30)); sleep(3); b.tap()
        let paper = app.descendants(matching: .any)["纸面"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 20)); sleep(1)
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { paper.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        app.buttons["写字"].tap()
        at(0.3, 0.62).press(forDuration: 0.02, thenDragTo: at(0.7, 0.6), withVelocity: .default, thenHoldForDuration: 0.05)
        usleep(600_000); XCTAssertEqual(numbers(paper)["笔画"], 1, "没写上：\(paper.value ?? "")")
        paper.pinch(withScale: 2, velocity: 1.5); sleep(1)
        let z = numbers(paper)
        print("DESKTEST pinch \(z)"); XCTAssertGreaterThan(z["缩放"] ?? 0, 130, "没有放大"); XCTAssertEqual(z["笔画"], 1, "捏合时误写了一笔")
        shot(app, "zoomed")
        app.buttons["橡皮"].tap()
        at(0.2, 0.3).press(forDuration: 0.02, thenDragTo: at(0.8, 0.45), withVelocity: .default, thenHoldForDuration: 0.05); usleep(600_000)
        let e = numbers(paper); print("DESKTEST erase \(e)"); XCTAssertGreaterThan(e["擦"] ?? 0, 0, "没擦掉")
        shot(app, "erased")
        app.buttons["撤销"].tap(); usleep(300_000); XCTAssertEqual(numbers(paper)["擦"], 0, "撤销没有用")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "%")).firstMatch.tap(); sleep(1)
        XCTAssertLessThan(abs((numbers(paper)["缩放"] ?? 0) - 100), 4)
        app.buttons["选中"].tap()
        at(0.5, 0.26).tap(); usleep(400_000)
        let s = numbers(paper); print("DESKTEST select \(s)"); XCTAssertGreaterThan(s["选中"] ?? 0, 0, "点图没选中")
        at(0.5, 0.26).press(forDuration: 0.05, thenDragTo: at(0.45, 0.55), withVelocity: .default, thenHoldForDuration: 0.1); usleep(600_000)
        XCTAssertGreaterThan(numbers(paper)["挪动"] ?? 0, 0, "没挪动"); shot(app, "moved")
        app.buttons["完成"].tap(); XCTAssertTrue(b.waitForExistence(timeout: 10)); sleep(2); shot(app, "kept")
        b.tap(); XCTAssertTrue(paper.waitForExistence(timeout: 20)); sleep(1); XCTAssertEqual(numbers(paper)["笔画"], 1, "改动没留住")
    }

    /// 改图里的部件：拖动、改字、撤销，代码跟着变
    func testParts() {
        let app = launch("parts")
        let pic = app.descendants(matching: .any)["图"].firstMatch
        XCTAssertTrue(pic.waitForExistence(timeout: 30)); sleep(2)
        XCTAssertEqual(numbers(pic)["选中"], 1, "没选中：\(pic.value ?? "")")
        shot(app, "part")
        let code = app.textFields["这一条的代码"]
        app.swipeUp(); XCTAssertTrue(code.waitForExistence(timeout: 10)); let old = code.value as? String ?? ""
        // A 在图的左边四分之一、中间
        let a = pic.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.45)), b = pic.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.42))
        a.press(forDuration: 0.05, thenDragTo: b, withVelocity: .default, thenHoldForDuration: 0.1); sleep(1)
        let now = code.value as? String ?? ""
        print("DESKTEST part \(old) -> \(now)"); XCTAssertTrue(now.contains("box (") && now != old, "代码没变：\(now)"); shot(app, "part-moved")
        app.buttons["撤销"].tap(); usleep(500_000); XCTAssertEqual(code.value as? String, old, "撤销没有用")
        // 两指放大：部件和代码都不动，点一下数字回到整张图
        let before = numbers(pic)["部件"]; pic.pinch(withScale: 2.5, velocity: 2); sleep(1); shot(app, "part-near")
        let near = numbers(pic)["缩放"] ?? 0; print("DESKTEST part zoom \(numbers(pic))"); XCTAssertGreaterThan(near, 130, "没有放大"); XCTAssertEqual(numbers(pic)["部件"], before)
        XCTAssertEqual(code.exists ? code.value as? String : old, old, "缩放时改到了图")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "放大到")).firstMatch.tap(); usleep(500_000); XCTAssertEqual(numbers(pic)["缩放"], 100)
        app.buttons["改好了"].tap(); sleep(2); shot(app, "part-done")
    }

    /// 插文本框、长按多选
    func testNote() {
        let app = launch("figures")
        let b = app.buttons["改版面"]
        XCTAssertTrue(b.waitForExistence(timeout: 30)); sleep(3); b.tap()
        let paper = app.descendants(matching: .any)["纸面"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 20)); sleep(1)
        let n = numbers(paper)["文字"] ?? 0
        app.buttons["文字"].tap(); paper.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).tap()
        let f = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "文本框里的字")).firstMatch
        XCTAssertTrue(f.waitForExistence(timeout: 10)); sleep(1); f.typeText("abc 123"); sleep(1); shot(app, "note")
        app.buttons["好了"].tap(); sleep(1); XCTAssertEqual(numbers(paper)["文字"], n + 1); XCTAssertEqual(numbers(paper)["选中"], 1)
        paper.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.72)).tap(); usleep(300_000)
        paper.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).press(forDuration: 0.8); usleep(500_000); shot(app, "multi")
        XCTAssertTrue(app.buttons["多选"].isSelected, "长按没有进入多选"); print("DESKTEST note \(numbers(paper))")
    }

    func testFigure() {
        let app = launch("write")
        let b = app.buttons["画图"]
        XCTAssertTrue(b.waitForExistence(timeout: 30)); sleep(1); b.tap()
        let g = app.buttons["电路"]
        XCTAssertTrue(g.waitForExistence(timeout: 20)); g.tap()
        let s = app.buttons["共射放大"]
        XCTAssertTrue(s.waitForExistence(timeout: 10)); s.tap(); sleep(1)
        let code = app.textViews["画图的代码"]
        XCTAssertTrue((code.value as? String ?? "").contains("npn"), "模板没有换上")
        shot(app, "figure")
        app.buttons["放进去"].tap(); sleep(2)
        let t = app.textViews["原文"]
        XCTAssertTrue(t.waitForExistence(timeout: 10)); XCTAssertTrue((t.value as? String ?? "").contains("@draw"), "没有放进原文")
        shot(app, "inserted"); print("DESKTEST figure ok")
    }
}
