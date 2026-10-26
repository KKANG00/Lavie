//
//  DailyReminderTests.swift
//  LavieTests
//
//  매일 기록 알림: 앞으로 7일 · 지난 시각과 기록한 날은 뺀다
//

import Foundation
import Testing
@testable import Lavie

struct DailyReminderTests {
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    @Test func sevenDaysAtNineSkippingRecordedAndPast() {
        let now = at(20, 18)
        let dates = DailyReminder.fireDates(now: now, minutes: 21 * 60, recordedDays: [])
        #expect(dates.count == 7)
        #expect(dates.first == at(20, 21))

        // 오늘 기록했으면 오늘 알림은 없다
        let recorded = DailyReminder.fireDates(now: now, minutes: 21 * 60, recordedDays: [Calendar.current.startOfDay(for: now)])
        #expect(recorded.first == at(21, 21))
        #expect(recorded.count == 6)

        // 밤 9시가 지났으면 내일부터
        let late = DailyReminder.fireDates(now: at(20, 22), minutes: 21 * 60, recordedDays: [])
        #expect(late.first == at(21, 21))
    }

    @Test func customTime() {
        let dates = DailyReminder.fireDates(now: at(20, 6), minutes: 7 * 60 + 30, recordedDays: [])
        #expect(dates.first == at(20, 7, 30))
    }
}
