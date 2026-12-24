import XCTest

/// 登录、并入没登录时写的稿子、收到网站上的稿子、退出。网站是假的，见 MockSite
final class AccountTests: XCTestCase {
    private func shot(_ app: XCUIApplication, _ n: String) { let s = XCTAttachment(screenshot: app.screenshot()); s.name = n; s.lifetime = .keepAlways; add(s) }
    private func card(_ app: XCUIApplication, _ t: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }

    func testSignIn() {
        let app = XCUIApplication(); app.launchArguments = ["-screen", "home", "-mock", "-AppleLanguages", "(zh-Hans)"]; app.launch()
        XCTAssertTrue(app.buttons["登录"].waitForExistence(timeout: 30))
        // 没登录时先写一份
        app.buttons["新建"].tap(); sleep(2); app.buttons["空白页"].tap() // 等菜单弹完，不然点不中
        let t = app.textViews.firstMatch; XCTAssertTrue(t.waitForExistence(timeout: 15)); t.typeText("local one"); sleep(1)
        app.buttons["完成"].tap(); sleep(1); app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(card(app, "local one").waitForExistence(timeout: 10))
        // 密码错了要说出来
        app.buttons["登录"].tap(); sleep(1); shot(app, "login")
        // 首页上也有一个“登录”，在这一页后面，要点前面这个
        func go() { let b = app.buttons.matching(NSPredicate(format: "label == %@", "登录")); b.element(boundBy: b.count - 1).tap() }
        let n = app.textFields["账号"], p = app.secureTextFields["密码"]
        n.tap(); n.typeText("林Test"); p.tap(); p.typeText("wrong-pass"); go()
        XCTAssertTrue(app.staticTexts["账号或密码不对。"].waitForExistence(timeout: 20)); shot(app, "wrong")
        p.tap(); p.typeText("pass-word-123") // 密码框重新点进去，一打字就会清掉原来的
        go()
        XCTAssertTrue(app.buttons["退出登录"].waitForExistence(timeout: 20), "没登录上")
        // 手机里有 400 个以前传过的字，网站只缺 10 个：不该全部重传
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "已同步")).firstMatch.waitForExistence(timeout: 20), "同步太久"); shot(app, "account")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "补写的字", "400")).firstMatch.exists)
        app.buttons["关闭"].tap()
        XCTAssertTrue(card(app, "网站上写的").waitForExistence(timeout: 10), "没收到网站上的稿子")
        XCTAssertTrue(card(app, "local one").exists, "没登录时写的没有并进来"); sleep(2); shot(app, "merged")
        // 退出以后看不到，再登录又回来
        app.buttons["账号 林Test"].tap(); app.buttons["退出登录"].tap(); sleep(1); app.buttons.matching(identifier: "退出登录").allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(app.textFields["账号"].waitForExistence(timeout: 20)); app.buttons["关闭"].tap(); sleep(1)
        XCTAssertFalse(card(app, "网站上写的").exists, "退出后还看得到"); XCTAssertFalse(card(app, "local one").exists)
        shot(app, "out")
    }
}
