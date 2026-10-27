//
//  TripDeleteUITests.swift
//  LavieUITests
//
//  여행 상세 › 편집 › 여행 삭제 뒤 여행 목록으로 돌아가는지 (샘플 데이터 · 시뮬레이터)
//

import XCTest

final class TripDeleteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testDeleteTripReturnsToList() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-didOnboard", "YES", "-LVSkipOnboarding", "YES", "-LVHideTips", "YES",
                                "-LVSeedUSTrip", "YES", "-LVTab", "trips", "-LVOpenTrip", "YES", "-LVOpenTripTitle", "미국"]
        app.launch()

        let edit = app.navigationBars.buttons["편집"]
        XCTAssertTrue(edit.waitForExistence(timeout: 8))
        edit.tap()
        let delete = app.buttons["여행 삭제"]
        var tries = 0
        while !delete.isHittable, tries < 8 {
            app.swipeUp()
            tries += 1
        }
        delete.tap()
        let confirm = app.buttons["삭제"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        // 상세의 편집 버튼이 사라지고 목록 제목이 보여야 한다
        XCTAssertTrue(app.staticTexts["여행"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars.buttons["편집"].waitForExistence(timeout: 2), "삭제한 여행 상세에 남아 있다")
        XCTAssertFalse(app.staticTexts["미국 서부 6박 7일"].exists)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
