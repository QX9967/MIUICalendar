import XCTest

final class CalendarTests: XCTestCase {
    let app = XCUIApplication()
    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchEnvironment["CALENDAR_UI_SESSION"] = UUID().uuidString
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-lastTab", "1", "-level", "1",
            "-defaultReminder", "-1", "-showSystem", "NO",
        ]
        if !name.contains("testDesktopIcon") { app.launchArguments += ["-syncDateIcon", "NO"] }
        app.launch()
    }
    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let b = app.buttons[id].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 5), "Missing " + id, file: file, line: line)
        b.tap()
    }
    func capture(_ label: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = label
        shot.lifetime = .keepAlways

        add(shot)
    }
    func testDesktopIcon() {
        let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func screen(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        let alert = spring.alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            screen("IconAlert")
            alert.buttons.firstMatch.tap()
        } else if app.alerts.firstMatch.exists {
            screen("IconAlert")
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["more"].waitForExistence(timeout: 5))
        let calendar = Calendar(identifier: .gregorian)
        let today = Date()
        let other = calendar.date(
            byAdding: .day, value: calendar.component(.day, from: today) > 1 ? -1 : 1, to: today)!
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        app.descendants(matching: .any)["date" + fmt.string(from: other)].firstMatch.tap()
        XCTAssertTrue(app.buttons["today"].waitForExistence(timeout: 3))
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 7)
        screen("DesktopIcon")
        app.activate()
        XCTAssertTrue(app.buttons["today"].waitForExistence(timeout: 4))
        XCTAssertFalse(alert.waitForExistence(timeout: 2))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap("more")
        tap("设置")
        let toggle = app.switches["syncDateIcon"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 4))
        XCTAssertEqual(toggle.value as? String, "1")
        screen("IconSettings")
    }

    func testTabsAndGestures() {
        capture("Month")
        tap("tab0")
        capture("Year")
        tap("month12")
        Thread.sleep(forTimeInterval: 0.8)
        tap("handle")
        capture("Collapsed")
        XCTAssertEqual(app.buttons["handle"].value as? String, "收起")
        tap("handle")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.31))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.62)))
        capture("Expanded")
        app.swipeLeft()
        capture("Next")
        tap("tab2")
        capture("Week")
        tap("tab3")
        capture("Day")
        tap("tab1")
    }
    func testVerticalFold() {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let other = cal.date(byAdding: .day, value: cal.component(.day, from: now) > 2 ? -2 : 2, to: now)!
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        let chosen = app.descendants(matching: .any)["date" + fmt.string(from: other)].firstMatch
        XCTAssertFalse(app.buttons["today"].exists)
        chosen.tap()
        capture("Picked")
        let today = app.buttons["today"]
        XCTAssertTrue(today.isHittable)
        XCTAssertEqual(today.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertLessThan(today.frame.maxY, app.buttons["tab1"].frame.minY)
        let original = chosen.frame
        let handle = app.buttons["handle"]
        let top = handle.frame.minY
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.04, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -125)), withVelocity: 170,
            thenHoldForDuration: 0.65)
        capture("Fold")
        XCTAssertEqual(handle.value as? String, "收起")
        XCTAssertLessThan(handle.frame.minY, top - 130)
        XCTAssertEqual(chosen.frame.midX, original.midX, accuracy: 2)
        XCTAssertTrue(chosen.isSelected)
        XCTAssertEqual(today.frame.midX, app.frame.midX, accuracy: 2)
        tap("jumpTitle")
        capture("Wheels")
        let toggle = app.switches["lunarToggle"].firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        capture("Lunar")
        tap("取消")
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertTrue(chosen.isSelected)
        let down = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        down.press(
            forDuration: 0.04, thenDragTo: down.withOffset(CGVector(dx: 0, dy: 158)), withVelocity: 230,
            thenHoldForDuration: 0.2)
        capture("Unfold")
        XCTAssertEqual(handle.value as? String, "常规")
        XCTAssertEqual(handle.frame.minY, top, accuracy: 2)
        tap("today")
        XCTAssertTrue(today.waitForNonExistence(timeout: 3))
    }
    func testNewTools() {
        tap("jumpTitle")
        let day = app.descendants(matching: .any)["wheel日"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 4))
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let old = cal.component(.day, from: now)
        XCTAssertEqual(day.value as? String, String(format: "%02d", old))
        let delta = old == 1 ? 1 : -1
        day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: delta == 1 ? 0.84 : 0.16)).tap()
        capture("ChangedDate")
        XCTAssertEqual(day.value as? String, String(format: "%02d", old + delta))
        tap("go")
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        let newKey = fmt.string(from: cal.date(byAdding: .day, value: delta, to: now)!)
        XCTAssertTrue(app.descendants(matching: .any)["date" + newKey].firstMatch.isSelected)
        tap("today")
        tap("more")
        tap("日期推算")
        tap("mode1")
        tap("calculate")
        capture("Interval")
        tap("mode2")
        tap("startDate")
        tap("go")
        tap("calculate")
        capture("Convert")
        tap("back")
        tap("add")
        let title = app.descendants(matching: .any)["title"].firstMatch
        title.tap()
        title.typeText("QA Calendar")
        tap("save")
        tap("more")
        tap("搜索日程")
        capture("Grouped")
        tap("filters")
        tap("完成")
        let query = app.textFields["query"]
        query.tap()
        query.typeText("QA")
        tap("searchHit")
        XCTAssertTrue(app.staticTexts["QA Calendar"].waitForExistence(timeout: 3))
    }
    func drag(_ at: XCUICoordinate, x: CGFloat = 0, y: CGFloat = 0, hold: TimeInterval = 0.12) {
        at.press(
            forDuration: 0.045, thenDragTo: at.withOffset(.init(dx: x, dy: y)), withVelocity: 280,
            thenHoldForDuration: hold)
        Thread.sleep(forTimeInterval: 0.55)
    }
    func testCardGestures() {
        let handle = app.buttons["handle"]
        let lunar = app.buttons["almanac"]
        let title = app.buttons["jumpTitle"]
        XCTAssertTrue(lunar.waitForExistence(timeout: 5))
        let original = title.label
        let at = lunar.coordinate(withNormalizedOffset: .init(dx: 0.81, dy: 0.48))
        drag(at, x: -213)
        XCTAssertEqual(title.label, original)
        XCTAssertEqual(handle.value as? String, "常规")
        drag(at, y: -134)
        capture("FoldFromLunar")
        XCTAssertEqual(handle.value as? String, "收起")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'festival'")).firstMatch
        XCTAssertTrue(row.isHittable)
        let card = row.coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.5))
        drag(card, x: -174)
        XCTAssertEqual(title.label, original)
        drag(card, y: 151)
        XCTAssertEqual(handle.value as? String, "常规")
        drag(row.coordinate(withNormalizedOffset: .init(dx: 0.15, dy: 0.25)), y: -110)
        XCTAssertEqual(handle.value as? String, "收起")
        drag(lunar.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.5)), y: 124)
        XCTAssertEqual(handle.value as? String, "常规")
        lunar.tap()
        XCTAssertTrue(app.staticTexts["近期节日和节气"].waitForExistence(timeout: 3) || app.buttons["查看当天"].exists)
    }
    func testDifferentMonthLengths() {
        let cal = Calendar(identifier: .gregorian)
        let handle = app.buttons["handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        let y = handle.frame.minY
        let from = app.coordinate(withNormalizedOffset: .init(dx: 0.79, dy: 0.34))
        var current = Date()
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        for _ in 0..<6 {
            current = cal.date(byAdding: .month, value: 1, to: current)!
            drag(from, x: -app.frame.width * 0.38)
            XCTAssertEqual(handle.frame.minY, y, accuracy: 1)
            XCTAssertTrue(app.descendants(matching: .any)["date" + fmt.string(from: current)].firstMatch.isSelected)
            let start = cal.date(from: cal.dateComponents([.year, .month], from: current))!
            let skip = (cal.component(.weekday, from: start) + 5) % 7
            if (skip + cal.range(of: .day, in: .month, for: start)!.count) > 35 {
                capture("SixRows")
                break
            }
        }
        tap("today")
    }
    func testRibbon() {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let next = cal.date(byAdding: .month, value: 1, to: now)!
        let title = app.buttons["jumpTitle"]
        let original = title.label
        let start = app.coordinate(withNormalizedOffset: .init(dx: 0.85, dy: 0.337))
        let width = app.frame.width
        drag(start, x: -width * 0.12, hold: 0.3)
        XCTAssertEqual(title.label, original)
        drag(start, x: -width * 0.46, hold: 0.6)
        capture("AfterSlide")
        let expected =
            String(cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: next)).day!)
            + "天后"
        XCTAssertTrue(title.label.contains(expected), title.label)
        if cal.component(.year, from: next) != cal.component(.year, from: now) {
            XCTAssertTrue(title.label.contains(String(cal.component(.year, from: next)) + "/1"), title.label)
        }
        drag(app.coordinate(withNormalizedOffset: .init(dx: 0.13, dy: 0.337)), x: width * 0.55)
        XCTAssertEqual(title.label, original)
        tap("handle")
        Thread.sleep(forTimeInterval: 0.55)
        let week = app.buttons["handle"].coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.5)).withOffset(
            .init(dx: 0, dy: -37))
        drag(week, x: -width * 0.5)
        capture("WeekSlide")
        XCTAssertTrue(title.label.contains("7天后"), title.label)
    }
    func testEightDays() throws {
        tap("tab3")
        let card = app.buttons["landscape"]
        XCTAssertTrue(card.waitForExistence(timeout: 4))
        var images = Set<Data>()
        var captions = Set<String>()
        for i in 0..<8 {
            if i != 0 { app.swipeLeft() }
            capture("Gallery" + String(i))
            let cg = try XCTUnwrap(card.screenshot().image.cgImage)
            let rect = CGRect(x: cg.width / 4, y: cg.height / 3, width: cg.width / 2, height: cg.height / 3)
            let middle = try XCTUnwrap(cg.cropping(to: rect))
            images.insert(try XCTUnwrap(UIImage(cgImage: middle).pngData()))
            captions.insert(String(try XCTUnwrap(card.label.split(separator: " ").last)))
        }
        XCTAssertEqual(images.count, 8)
        XCTAssertEqual(captions.count, 8)
    }
    func testDailyPictures() {
        tap("tab3")
        let card = app.buttons["landscape"]
        XCTAssertTrue(card.waitForExistence(timeout: 4))
        capture("Scenic")
        let original = card.label
        app.swipeLeft()
        capture("ScenicNext")
        XCTAssertNotEqual(card.label.split(separator: " ").last, original.split(separator: " ").last)
        tap("today")
        Thread.sleep(forTimeInterval: 0.55)
        XCTAssertEqual(card.label, original)
        tap("more")
        tap("切换到时间轴")
        capture("Timeline")
        XCTAssertFalse(card.exists)
        tap("more")
        tap("切换到图像台历")
        XCTAssertTrue(card.waitForExistence(timeout: 4))
        card.tap()
        tap("取消")
    }
    func testRoutes() {
        tap("more")
        capture("Menu")
        tap("日期跳转")
        tap("go")
        tap("more")
        tap("日期推算")
        capture("Calculator")
        tap("calculate")
        tap("知道了")
        let number = app.textFields["number"]
        number.tap()
        number.typeText("10")
        tap("calculate")
        capture("Calculated")
        tap("查看日期")
        tap("more")
        tap("搜索日程")
        capture("Search")
        tap("back")
        tap("more")
        tap("设置")
        capture("Settings")
        tap("完成")
    }
    func testEditors() {
        tap("add")
        capture("New")
        for name in ["生日", "纪念日", "倒数日", "日程"] {
            tap("kind" + name)
            capture(name)
        }
        tap("save")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 3))
        tap("知道了")
        tap("取消")
    }
    func testPersistence() {
        let name = "QA" + String(Int(Date().timeIntervalSince1970))
        tap("add")
        let title = app.descendants(matching: .any)["title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        title.tap()
        title.typeText(name)
        tap("save")
        let row = app.staticTexts[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        capture("Details")
        tap("edit")
        capture("EditForm")
        let change = app.descendants(matching: .any)["title"].firstMatch

        XCTAssertTrue(change.waitForExistence(timeout: 4))
        change.tap()
        change.typeText("B")
        tap("save")
        let updated = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", name, "B")
        ).firstMatch
        XCTAssertTrue(updated.waitForExistence(timeout: 5))
        updated.tap()
        Thread.sleep(forTimeInterval: 0.7)
        tap("delete")
        tap("确认删除")
        XCTAssertTrue(updated.waitForNonExistence(timeout: 4))
    }
    func testTools() {
        tap("more")
        tap("设置")
        tap("轮班设置")
        XCTAssertTrue(app.textFields["shift0"].waitForExistence(timeout: 5))
        capture("Shifts")
        app.navigationBars.buttons.firstMatch.tap()
        tap("从文本导入")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("Tomorrow 14:00")
        tap("提取日程")
        XCTAssertTrue(app.descendants(matching: .any)["title"].firstMatch.waitForExistence(timeout: 5))
        tap("取消")
    }
    func testDeniedCalendar() {
        tap("more")
        tap("设置")
        Thread.sleep(forTimeInterval: 0.8)
        app.swipeUp(velocity: .slow)
        let toggle = app.descendants(matching: .any)["systemCalendar"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if !toggle.isHittable { app.swipeUp() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = spring.buttons.matching(
            NSPredicate(
                format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS[c] %@", "不允许", "Don", "None")
        ).firstMatch
        if deny.waitForExistence(timeout: 4) { deny.tap() }
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capture("Denied")
        tap("知道了")
        tap("完成")
        tap("add")
        tap("取消")
    }

    func testFestivalPreferences() {
        func openPage() {
            tap("more")
            tap("设置")
            tap("节日与提醒")
        }
        openPage()
        let holiday = app.switches["holidayToggle"].firstMatch
        let term = app.switches["termToggle"].firstMatch
        XCTAssertTrue(holiday.waitForExistence(timeout: 5))
        holiday.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let compact = app.frame.width < 380
        let choice = spring.buttons.matching(
            NSPredicate(
                format: compact ? "label CONTAINS[c] 'Don' OR label == '不允许'" : "label == 'Allow' OR label == '允许'")
        ).firstMatch
        if choice.waitForExistence(timeout: 2) { choice.tap() }
        term.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let status = app.staticTexts["festivalNext"].firstMatch
        let denied = app.buttons["notificationDenied"]
        let allowed = status.waitForExistence(timeout: 4)
        if allowed {
            capture("FestivalOn")
            let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day, .hour], from: Date())
            if parts.month == 12 && parts.day == 20 && (parts.hour ?? 0) >= 9 && (parts.hour ?? 0) < 23 {
                let banner = spring.descendants(matching: .any).matching(
                    NSPredicate(format: "label CONTAINS '今天是澳门回归纪念日'")
                ).firstMatch
                if banner.waitForExistence(timeout: 8) {
                    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                    shot.name = "FestivalBanner"
                    shot.lifetime = .keepAlways
                    add(shot)
                    banner.tap()
                    XCTAssertTrue(app.buttons["more"].waitForExistence(timeout: 6))
                    XCTAssertFalse(app.buttons["today"].exists)
                    openPage()
                }
                XCTAssertTrue(
                    app.staticTexts.matching(NSPredicate(format: "label CONTAINS '冬至'")).firstMatch.waitForExistence(
                        timeout: 6))
            }
        } else {
            XCTAssertTrue(denied.waitForExistence(timeout: 5))
            capture("FestivalDenied")
        }
        app.terminate()
        app.launch()
        openPage()
        XCTAssertTrue(holiday.waitForExistence(timeout: 4))
        XCTAssertEqual(holiday.value as? String, "1")
        XCTAssertEqual(term.value as? String, "1")
        if allowed {
            XCTAssertTrue(status.waitForExistence(timeout: 5))
        } else {
            XCTAssertTrue(denied.waitForExistence(timeout: 5))
        }
        for toggle in [term, holiday] {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        XCTAssertFalse(status.exists)
        XCTAssertFalse(denied.exists)
    }

    func testFestivalRefresh() {
        tap("more")
        tap("设置")
        tap("节日与提醒")
        tap("refreshFestivals")
        let result = app.staticTexts["syncStatus"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        let done = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS '已更新' OR label CONTAINS '沿用'"), object: result)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 30), .completed)
        let message = result.label
        print("Festival refresh", message)
        capture("FestivalRefresh")
        app.terminate()
        app.launch()
        tap("more")
        tap("设置")
        tap("节日与提醒")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, message)
    }
}
