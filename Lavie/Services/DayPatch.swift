//
//  DayPatch.swift
//  Lavie
//
//  AI 출력 형식. 하루 전체를 다시 쓰지 않고 "바뀐 것만" 받는다(토큰 절약).
//  - 블록: add / update(바뀐 필드만) / remove. 기존 블록은 짧은 id(b1, b2…)로 가리킨다.
//  - 하루 요약(기분 · 음악 · 날씨): 새 입력에서 드러났을 때만. 빈 값 = 그대로.
//  - 사용자가 직접 고친 블록 · 기분 · 날씨는 AI가 덮어쓰지 않는다(적용 단계에서 막는다).
//

import Foundation
import FoundationModels

@Generable
nonisolated struct DayPatch: Sendable {
    /// 문장 끝(말투)은 정하지 않는다. 프롬프트의 [요약 말투] 줄을 따르게 한다
    @Guide(description: "하루 전체를 한 문장(60자 이내)으로 요약. 기존 블록 + 새 입력 기준. 한 일만 나열하지 말고 그날의 감정 · 느낌도 간단히 담는다. 말투 · 문장 끝은 [요약 말투]를 따른다")
    var summary: String

    /// 모델이 changes를 한두 개만 내고 끝내는 경우가 있어(실측) 먼저 개수를 세게 한다
    @Guide(description: "새 입력에서 블록으로 만들거나 고칠 일의 개수")
    var changeCount: Int = 0

    @Guide(description: "새 입력에 나온 일마다 하나씩, changeCount개. 바뀌지 않은 기존 블록은 넣지 않는다")
    var changes: [BlockChange]

    @Guide(description: "하루 전체 기분을 나타내는 얼굴 이모지 하나. 새 입력으로 바뀌지 않으면 빈 문자열")
    var mood: String = ""

    @Guide(description: "말에 나온 그날의 노래 제목. 없으면 빈 문자열")
    var songTitle: String = ""

    @Guide(description: "그 노래의 가수. 모르면 빈 문자열")
    var songArtist: String = ""

    @Guide(description: "공연 · 전시 · 경기 · 생일/기념일 · 처음 해본 일처럼 특별한 날이면 그 종류, 아니면 none")
    var special: PatchSpecial = .none

    @Guide(description: "특별한 날이면 짧은 제목(예: 데이식스 콘서트). 아니면 빈 문자열")
    var specialTitle: String = ""

    /// 선택 필드면 모델이 아무 값이나 채워서(실측) 필수 + none으로 둔다
    @Guide(description: "말 속에 날씨 언급이 있을 때만 해당 값. 언급이 없으면 none")
    var weather: PatchWeather = .none

    /// 의미 없는 글자 · 하루와 상관없는 글이면 보내기 전 검사(InputCheck)를 지나도 여기서 걸러진다
    @Guide(description: "새 입력이 의미 없는 글자이거나 하루에 있었던 일 이야기가 아니면 true. 그때는 changes를 비운다")
    var notADay: Bool = false
}

/// 모든 필드를 필수로 둔다. 선택 필드는 모델이 자주 건너뛰어서(실측) 빈 값 = "없음/그대로"로 표현한다.
@Generable
nonisolated struct BlockChange: Sendable {
    var action: PatchAction

    @Guide(description: "update/remove면 기존 블록 id(예: b2), add면 빈 문자열")
    var target: String = ""

    var slot: PatchSlot = .afternoon

    @Guide(description: "HH:mm. 말에 시각이 없으면 빈 문자열")
    var time: String = ""

    var kind: PatchKind = .activity

    @Guide(description: "무엇을 했는지 한 줄(25자 이내). update에서 그대로면 빈 문자열")
    var text: String = ""

    @Guide(description: "먹거나 마신 것. 없으면 빈 문자열")
    var food: String = ""

    @Guide(description: "장소 이름(집 · 회사 포함). 없으면 빈 문자열")
    var place: String = ""

    @Guide(description: "함께한 사람 전체 목록. 없거나 그대로면 빈 배열")
    var people: [String] = []
}

@Generable
nonisolated enum PatchAction: Sendable {
    case add, update, remove
}

@Generable
nonisolated enum PatchSlot: Sendable {
    case morning, lunch, afternoon, dinner, night

    var slot: Slot {
        switch self {
        case .morning: .morning
        case .lunch: .lunch
        case .afternoon: .afternoon
        case .dinner: .dinner
        case .night: .night
        }
    }
}

@Generable
nonisolated enum PatchKind: Sendable {
    case activity, meal

    var kind: BlockKind { self == .meal ? .meal : .activity }
}

@Generable
nonisolated enum PatchSpecial: Sendable {
    case none, concert, exhibition, sports, anniversary, first, other

    var kind: SpecialKind? {
        switch self {
        case .none: nil
        case .concert: .concert
        case .exhibition: .exhibition
        case .sports: .sports
        case .anniversary: .anniversary
        case .first: .first
        case .other: .other
        }
    }
}

@Generable
nonisolated enum PatchWeather: Sendable {
    case none, clear, partlyCloudy, cloudy, rain, snow, thunder, fog

    var condition: WeatherCondition? {
        switch self {
        case .none: nil
        case .clear: .clear
        case .partlyCloudy: .partlyCloudy
        case .cloudy: .cloudy
        case .rain: .rain
        case .snow: .snow
        case .thunder: .thunder
        case .fog: .fog
        }
    }
}

extension DayPatch {
    /// 요약이 비었거나, 내용 없는 add · 아무것도 안 바꾸는 update가 있으면 빈 응답으로 본다
    nonisolated var isBlank: Bool {
        if summary.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        return changes.contains { change in
            switch change.action {
            case .add: change.text.isEmpty
            case .update: change.text.isEmpty && change.place.isEmpty && change.food.isEmpty
                && change.people.isEmpty && change.time.isEmpty
            case .remove: change.target.isEmpty
            }
        }
    }
}
