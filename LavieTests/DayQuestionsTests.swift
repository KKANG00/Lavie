//
//  DayQuestionsTests.swift
//  LavieTests
//
//  빈 하루 질문 고르기: 날짜마다 고정 · 시간대 묶음 · 묶음이 다 차 있는지
//

import Foundation
import Testing
@testable import Lavie

private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
}

@MainActor
struct DayQuestionsTests {
    @Test func poolCoversEveryGroup() {
        for slot in Slot.allCases {
            let questions = DayQuestions.pool[slot] ?? []
            #expect(questions.count >= 5, "\(slot) 묶음이 비었어요")
            #expect(Set(questions).count == questions.count)
            #expect(questions.allSatisfy { $0.hasSuffix("?") || $0.hasSuffix("요") })
        }
        #expect(DayQuestions.pool.values.joined().count >= 30)
    }

    @Test func sameDateGivesSameQuestion() {
        let day = at(20, 0)
        let morning = DayQuestions.question(for: day, now: at(20, 8))
        #expect(DayQuestions.question(for: day, now: at(20, 9, 30)) == morning)
        #expect(DayQuestions.question(for: day.addingTimeInterval(3600 * 5), now: at(20, 10)) == morning)
        #expect(DayQuestions.seed(of: at(20, 1)) == DayQuestions.seed(of: at(20, 23)))
    }

    @Test func questionChangesAcrossDays() {
        // 2주 동안 지난 날 질문이 한 가지로만 나오지 않는다
        let now = at(31, 12)
        let questions = Set((1...14).map { DayQuestions.question(for: at($0, 0), now: now) })
        #expect(questions.count > 2)
    }

    @Test func todayUsesCurrentTimeGroup() {
        let today = at(20, 0)
        #expect(DayQuestions.group(for: today, now: at(20, 8)) == .morning)
        #expect(DayQuestions.group(for: today, now: at(20, 12, 30)) == .lunch)
        #expect(DayQuestions.group(for: today, now: at(20, 15)) == .afternoon)
        #expect(DayQuestions.group(for: today, now: at(20, 19)) == .dinner)
        #expect(DayQuestions.group(for: today, now: at(20, 23)) == .night)
        #expect(DayQuestions.group(for: today, now: at(20, 2)) == .night)
        let lunch = DayQuestions.question(for: today, now: at(20, 12, 30))
        #expect(DayQuestions.pool[.lunch]?.contains(lunch) == true)
    }

    @Test func pastDaysUseNightGroup() {
        let now = at(20, 9)
        #expect(DayQuestions.group(for: at(19, 0), now: now) == .night)
        #expect(DayQuestions.group(for: at(3, 0), now: now) == .night)
        let past = DayQuestions.question(for: at(19, 0), now: now)
        #expect(DayQuestions.pool[.night]?.contains(past) == true)
        // 밤 묶음은 지난 날에도 나오므로 "오늘"이 없다
        #expect(DayQuestions.pool[.night]?.allSatisfy { !$0.contains("오늘") } == true)
    }

    @Test func welcomeQuestion() {
        #expect(DayQuestions.welcome(isToday: true).contains("오늘"))
        #expect(DayQuestions.welcome(isToday: false).contains("이날"))
    }
}
