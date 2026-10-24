//
//  DayQuestionsTests.swift
//  LavieTests
//
//  빈 하루 질문: 하루 전체 질문이 대부분 · 시간대 질문은 가끔 · 날짜마다 고정 · 한 바퀴 동안 안 겹침
//

import Foundation
import Testing
@testable import Lavie

private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 10) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

@MainActor
struct DayQuestionsTests {
    @Test func poolsAreShapedByPolicy() {
        #expect(DayQuestions.dayPool.count >= 30)
        #expect(Set(DayQuestions.dayPool).count == DayQuestions.dayPool.count)
        let slotCount = DayQuestions.slotPool.values.joined().count
        #expect(slotCount <= 10, "시간대 질문은 10개 안쪽")
        for slot in Slot.allCases { #expect(!(DayQuestions.slotPool[slot] ?? []).isEmpty) }
        let all = DayQuestions.dayPool + Array(DayQuestions.slotPool.values.joined())
        #expect(all.allSatisfy { $0.hasSuffix("?") || $0.hasSuffix("요") })
    }

    @Test func sameDateGivesSameQuestionAllDayExceptSlotDays() {
        // 지난 날은 시각과 상관없이 늘 같다
        let past = at(10, 0)
        #expect(DayQuestions.question(for: past, now: at(20, 8)) == DayQuestions.question(for: past, now: at(20, 22)))
    }

    @Test func noRepeatWithinOneCycle() {
        let now = at(1, 12, month: 12)
        let count = DayQuestions.dayPool.count
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let days = (0..<count).map { Calendar.current.date(byAdding: .day, value: $0, to: start)! }
        let questions = days.map { DayQuestions.question(for: $0, now: now) }
        #expect(Set(questions).count == count)
    }

    @Test func pastDaysSayThatDay() {
        let now = at(20, 9)
        for d in 1...19 {
            #expect(!DayQuestions.question(for: at(d, 0), now: now).contains("오늘"))
        }
    }

    @Test func slotQuestionsAreRareAndOnlyToday() {
        let slotQuestions = Set(DayQuestions.slotPool.values.joined())
        // 오늘을 한 달 동안 점심때 본다고 치면 시간대 질문은 4일에 한 번꼴
        let todayHits = (1...28).filter { d in
            slotQuestions.contains(DayQuestions.question(for: at(d, 0, month: 11), now: at(d, 12, 30, month: 11)))
        }.count
        #expect(todayHits >= 5 && todayHits <= 9)
        // 지난 날엔 시간대 질문이 안 나온다
        #expect((1...19).allSatisfy { !slotQuestions.contains(DayQuestions.question(for: at($0, 0), now: at(20, 12, 30))) })
    }

    @Test func fewRecordsGetBroadQuestions() {
        let now = at(20, 12, 30)
        let starters = Set(DayQuestions.starterPool)
        for d in 1...20 {
            let q = DayQuestions.question(for: at(d, 0), recordedDays: 3, now: now)
            let original = q.replacingOccurrences(of: "이날", with: "오늘")
            #expect(starters.contains(original))
        }
        // 쌓이면 넓은 질문 대신 하루 전체 · 시간대 질문
        let later = DayQuestions.question(for: at(19, 0), recordedDays: 30, now: now).replacingOccurrences(of: "이날", with: "오늘")
        #expect(!starters.contains(later))
    }

    @Test func welcomeQuestion() {
        #expect(DayQuestions.welcome(isToday: true).contains("오늘"))
        #expect(DayQuestions.welcome(isToday: false).contains("이날"))
    }
}
