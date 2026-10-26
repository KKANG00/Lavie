//
//  WipeAllUITests.swift
//  LavieUITests
//
//  설정 › 모든 기록 지우기를 실제로 눌러 앱이 꺼지지 않는지 (샘플 데이터 · 시뮬레이터)
//

import XCTest

final class WipeAllUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWipeAllKeepsAppRunning() throws {
        let app = XCUIApplication()
        // 샘플을 다시 넣은 상태에서 시작 (기록 · 여행 · 장소가 있는 날)
        app.launchArguments += ["-didOnboard", "YES", "-LVSkipOnboarding", "YES", "-LVHideTips", "YES",
                                "-organizeConsent", "accepted", "-LVSeedUSTrip", "YES", "-LVDaysAgo", "1"]
        app.launch()

        app.buttons["설정"].firstMatch.tap()
        let wipe = app.buttons["모든 기록 지우기"]
        var tries = 0
        while !wipe.isHittable, tries < 12 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(wipe.waitForExistence(timeout: 5))
        wipe.tap()
        let confirm = app.alerts.buttons["모두 지우기"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        // 몇 초 동안 앱이 살아 있어야 한다
        sleep(4)
        XCTAssertEqual(app.state, .runningForeground, "모든 기록 지우기 뒤 앱이 꺼졌다")
        if app.buttons["완료"].exists { app.buttons["완료"].tap() }
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground, "설정을 닫은 뒤 앱이 꺼졌다")
        app.tabBars.buttons["여행"].firstMatch.tap()
        sleep(1)
        app.tabBars.buttons["모아보기"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
