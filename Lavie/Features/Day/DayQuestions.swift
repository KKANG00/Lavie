//
//  DayQuestions.swift
//  Lavie
//
//  빈 하루 가운데에 보여 줄 한 줄 질문 (디자인 "빈 하루 D").
//  오늘이면 지금 시간대 묶음, 지난 날이면 밤 묶음에서 날짜로 하나를 고른다 (같은 날 · 같은 시간대면 늘 같은 질문).
//  있었던 일을 떠올리게 하는 가벼운 질문만. 마음을 캐묻지 않는다.
//

import Foundation

enum DayQuestions {
    /// 기록이 하나도 없을 때 (첫 실행)
    static func welcome(isToday: Bool) -> String {
        isToday ? "오늘은 어떤\n하루였어요?" : "이날은 어떤\n하루였어요?"
    }

    /// 시간대별 질문. 밤 묶음은 지난 날에도 쓰므로 "오늘"을 넣지 않는다
    static let pool: [Slot: [String]] = [
        .morning: [
            "오늘 아침은\n뭐 먹었어요?",
            "몇 시쯤\n일어났어요?",
            "오늘 아침엔\n뭐부터 했어요?",
            "아침 커피는\n어디서 마셨어요?",
            "아침에 처음 간 곳은\n어디였어요?",
            "오늘 아침\n날씨는 어땠어요?",
        ],
        .lunch: [
            "오늘 점심은\n누구랑 먹었어요?",
            "점심 메뉴는\n뭐였어요?",
            "점심 먹은 곳은\n어디였어요?",
            "점심시간엔\n뭐 하면서 쉬었어요?",
            "오전엔\n뭘 했어요?",
            "점심 먹고\n어디 들렀어요?",
        ],
        .afternoon: [
            "오후엔 주로\n어디에 있었어요?",
            "오늘 오후엔\n뭘 했어요?",
            "오후에 만난 사람이\n있어요?",
            "간식이나 커피는\n챙겨 먹었어요?",
            "오후에 들른 곳이\n있어요?",
            "오늘 가장 오래\n한 일은 뭐예요?",
        ],
        .dinner: [
            "저녁은\n뭐 먹었어요?",
            "저녁은 누구랑\n같이 했어요?",
            "오늘 저녁엔\n어디에 있었어요?",
            "저녁 먹고\n뭐 했어요?",
            "돌아오는 길에\n들른 곳 있어요?",
            "집에는\n몇 시쯤 왔어요?",
        ],
        .night: [
            "하루를 어떻게\n마무리했어요?",
            "자기 전에\n뭐 했어요?",
            "제일 맛있게 먹은 건\n뭐였어요?",
            "누구랑 가장 많이\n이야기했어요?",
            "가장 오래 머문 곳은\n어디였어요?",
            "기억해 두고 싶은\n장면이 있어요?",
        ],
    ]

    /// 오늘이면 지금 시각의 시간대, 지난 날(과 앞날)은 밤
    static func group(for date: Date, now: Date = .now) -> Slot {
        Calendar.current.isDate(date, inSameDayAs: now) ? Slot.from(minutes: now.minutesOfDay) : .night
    }

    /// 그날의 질문. 날짜를 씨앗으로 고르므로 다시 열어도 같다
    static func question(for date: Date, now: Date = .now) -> String {
        let questions = pool[group(for: date, now: now)] ?? []
        guard !questions.isEmpty else { return welcome(isToday: false) }
        return questions[seed(of: date) % questions.count]
    }

    /// 날짜 → 고정된 수 (yyyyMMdd를 섞는다. 앱을 다시 켜도 같아야 해서 hashValue는 쓰지 않는다)
    static func seed(of date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var x = UInt64((c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0))
        x = (x ^ (x >> 16)) &* 0x45D9F3B
        x = (x ^ (x >> 16)) &* 0x45D9F3B
        x ^= x >> 16
        return Int(x % 1_000_003)
    }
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
