//
//  DayQuestions.swift
//  Lavie
//
//  빈 하루 가운데에 보여 줄 한 줄 질문 (디자인 "빈 하루 D").
//  단계: 기록이 하나도 없으면 환영 질문 → 기록한 날이 7일 전까지는 기록을 이끄는 넓은 질문(starterPool)
//  → 그 뒤엔 "하루 전체" 질문(dayPool)에 오늘을 볼 때 4일에 하루쯤 지금 시간대 질문을 섞는다.
//  지난 날은 "오늘" → "이날"로 바꿔 보여 준다.
//  날짜 순서대로 한 바퀴를 다 돈 뒤에야 같은 질문이 다시 나온다.
//  있었던 일을 떠올리게 하는 가벼운 질문만. 마음을 캐묻거나 부정적인 걸 끌어내지 않는다.
//

import Foundation

enum DayQuestions {
    /// 기록이 하나도 없을 때 (첫 실행)
    static func welcome(isToday: Bool) -> String {
        isToday ? "오늘은 어떤\n하루였어요?" : "이날은 어떤\n하루였어요?"
    }

    /// 기록이 아직 적을 때: 하루를 통째로 털어놓게 하는 넓은 질문
    static let starterPool: [String] = [
        "오늘 하루는\n어땠어요?",
        "오늘 있었던 일,\n생각나는 대로 들려주세요",
        "오늘은 어디\n다녀왔어요?",
        "오늘 누구를\n만났어요?",
        "오늘은 뭘\n먹었어요?",
        "오늘 가장 기억에\n남는 건요?",
        "오늘 하루, 짧게라도\n남겨 볼까요?",
        "오늘은 뭐 하면서\n보냈어요?",
    ]

    /// 기록한 날이 이만큼 쌓이면 starterPool → dayPool
    static let starterUntilDays = 7

    /// 기록이 쌓인 뒤: 하루 전체 질문 (대부분 이쪽)
    static let dayPool: [String] = [
        "가장 기억에 남는\n순간은 뭐였어요?",
        "오늘 처음 해 본 일이\n있어요?",
        "오늘 웃었던 순간이\n있어요?",
        "제일 맛있게 먹은 건\n뭐였어요?",
        "누구랑 가장 많이\n이야기했어요?",
        "가장 오래 머문 곳은\n어디였어요?",
        "오늘 들은 노래 중에\n기억나는 게 있어요?",
        "사진으로 남긴 게\n있어요?",
        "오늘 하루를 한 단어로\n말하면요?",
        "뜻밖이었던 일이\n있었어요?",
        "누군가에게 고마웠던\n일이 있어요?",
        "오늘 걷다가 본 것 중\n기억나는 게 있어요?",
        "오늘 산 것 중에\n기억나는 게 있어요?",
        "오늘 연락한 사람이\n있어요?",
        "평소랑 달랐던 게\n있었어요?",
        "오늘 가장 바빴던 때는\n언제였어요?",
        "잠깐이라도 쉰 순간이\n있었어요?",
        "오늘 다닌 길을\n떠올려 볼까요?",
        "오늘 처음 가 본 곳이\n있어요?",
        "오늘 마신 것 중에\n제일 좋았던 건요?",
        "누구를 만났는지부터\n적어 볼까요?",
        "오늘 끝낸 일이\n있어요?",
        "오늘 본 영상이나 책이\n있어요?",
        "날씨 때문에 달라진 게\n있었어요?",
        "오늘 칭찬받거나\n칭찬한 일이 있어요?",
        "기억해 두고 싶은\n장면이 있어요?",
        "오늘 가장 편했던\n순간은요?",
        "오늘 몸을 움직인 일이\n있어요?",
        "혼자 있던 시간엔\n뭐 했어요?",
        "오늘 대화 중에\n기억나는 말이 있어요?",
        "다시 해 보고 싶은 게\n있었어요?",
    ]

    /// 시간대 질문 (적게. 오늘을 볼 때 가끔만)
    static let slotPool: [Slot: [String]] = [
        .morning: ["오늘 아침은\n뭐 먹었어요?", "아침에 처음 간 곳은\n어디였어요?"],
        .lunch: ["오늘 점심은\n누구랑 먹었어요?", "점심 메뉴는\n뭐였어요?"],
        .afternoon: ["오후엔 주로\n어디에 있었어요?"],
        .dinner: ["저녁은 누구랑\n같이 했어요?", "저녁 먹고\n뭐 했어요?"],
        .night: ["자기 전에\n뭐 했어요?"],
    ]

    /// 다섯 점 중 칠할 시간대: 오늘이면 지금 시각, 지난 날(과 앞날)은 밤
    static func group(for date: Date, now: Date = .now) -> Slot {
        Calendar.current.isDate(date, inSameDayAs: now) ? Slot.from(minutes: now.minutesOfDay) : .night
    }

    /// 오늘이면서 4일에 하루쯤만 시간대 질문
    static let slotQuestionEvery = 4

    /// 그날의 질문. 날짜로 고르므로 다시 열어도 같다
    static func question(for date: Date, recordedDays: Int = starterUntilDays, now: Date = .now) -> String {
        let isToday = Calendar.current.isDate(date, inSameDayAs: now)
        let n = dayNumber(of: date)
        if recordedDays < starterUntilDays {
            let question = starterPool[n % starterPool.count]
            return isToday ? question : question.replacingOccurrences(of: "오늘", with: "이날")
        }
        if isToday, n % slotQuestionEvery == 0, let slotQuestions = slotPool[Slot.from(minutes: now.minutesOfDay)], !slotQuestions.isEmpty {
            return slotQuestions[(n / slotQuestionEvery) % slotQuestions.count]
        }
        // 서로소 보폭으로 걸으면 한 바퀴(질문 수만큼의 날)를 다 돌기 전엔 겹치지 않는다
        let question = dayPool[(n * stride) % dayPool.count]
        return isToday ? question : question.replacingOccurrences(of: "오늘", with: "이날")
    }

    /// 질문 수와 서로소인 보폭 (연속한 날에 비슷한 질문이 붙지 않게 건너뛴다)
    static var stride: Int {
        [11, 13, 17, 19, 23].first { gcd($0, dayPool.count) == 1 } ?? 1
    }

    /// 날짜 → 2000-01-01부터 며칠째 (앱을 다시 켜도 같다)
    static func dayNumber(of date: Date) -> Int {
        let calendar = Calendar.current
        let origin = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1))!
        return max(0, calendar.dateComponents([.day], from: origin, to: calendar.startOfDay(for: date)).day ?? 0)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
}

extension Slot {
    /// 빈 칸에 보여줄 질문 (온보딩 정리 예시)
    var emptyQuestion: String {
        switch self {
        case .morning: "몇 시에 일어났어요?"
        case .lunch: "점심은 뭐 먹었어요?"
        case .afternoon: "어디에 있었어요?"
        case .dinner: "누구랑 먹었어요?"
        case .night: "하루를 어떻게 마무리했어요?"
        }
    }
}
