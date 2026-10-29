//
//  QuotaResetUITests.swift
//  LavieUITests
//
//  베타 기간용 숨은 기능: 설정 › 버전을 10번 누르면 오늘 정리 횟수가 0이 된다
//  길게 누르면 마지막 정리 실패 원인이 보인다 (초기화는 하지 않는다)
//

import XCTest

final class QuotaResetUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTenTapsOnVersionResetsQuota() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-didOnboard", "YES", "-LVSkipOnboarding", "YES", "-LVHideTips", "YES", "-LVQuotaUsed", "3"]
        app.launch()

        app.buttons["설정"].firstMatch.tap()
        let version = app.descendants(matching: .any)["settings.version"].firstMatch
        var tries = 0
        while !version.isHittable, tries < 12 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        for _ in 0..<9 { version.tap() }
        let done = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '초기화됨' OR value CONTAINS '초기화됨'")).firstMatch
        XCTAssertFalse(done.exists, "9번에 초기화되면 안 된다")
        version.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 2))
    }

    @MainActor
    func testLongPressOnVersionShowsLastFailureWithoutReset() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-didOnboard", "YES", "-LVSkipOnboarding", "YES", "-LVHideTips", "YES", "-LVQuotaUsed", "3"]
        app.launch()

        app.buttons["설정"].firstMatch.tap()
        let version = app.descendants(matching: .any)["settings.version"].firstMatch
        var tries = 0
        while !version.isHittable, tries < 12 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        let failure = app.staticTexts["마지막 정리 실패"]
        XCTAssertFalse(failure.exists)
        version.press(forDuration: 1.0)
        XCTAssertTrue(failure.waitForExistence(timeout: 2))
        let done = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '초기화됨' OR value CONTAINS '초기화됨'")).firstMatch
        XCTAssertFalse(done.exists, "길게 누르기는 초기화하면 안 된다")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}
