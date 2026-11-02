//
//  TipCloseUITests.swift
//  LavieUITests
//
//  팁(TipKit 팝오버)의 X를 누르면 닫힌다
//

import XCTest

final class TipCloseUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testToneTipCloses() throws {
        try assertTipCloses(title: "하루요약 말투", args: ["-LVShowToneTip", "YES", "-LVMockParser", "YES", "-LVSeedRecord", "first", "-LVDaysAgo", "5"])
    }

    @MainActor
    func testFirstRecordTipCloses() throws {
        try assertTipCloses(title: "여기를 눌러 첫 하루를 남겨 보세요", args: ["-LVShowTips", "YES", "-LVDaysAgo", "40"])
    }

    @MainActor
    private func assertTipCloses(title: String, args: [String]) throws {
        let app = XCUIApplication()
        app.launchArguments += ["-didOnboard", "YES", "-LVSkipOnboarding", "YES"] + args
        app.launch()

        let tip = app.staticTexts[title].firstMatch
        XCTAssertTrue(tip.waitForExistence(timeout: 15), "팁이 떠야 한다")
        let before = XCTAttachment(screenshot: app.screenshot())
        before.name = "before"
        before.lifetime = .keepAlways
        add(before)
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close' OR label CONTAINS '닫기'")).firstMatch
        XCTAssertTrue(close.exists, "닫기 버튼")
        close.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: tip)
        waitForExpectations(timeout: 3)
    }
}
