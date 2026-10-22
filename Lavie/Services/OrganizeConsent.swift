//
//  OrganizeConsent.swift
//  Lavie
//
//  하루 정리(글을 Claude로 보내기) 동의. 동의 전에는 아무것도 보내지 않는다(App Review 5.1.2(i)).
//  온보딩 · 첫 기록 뒤 카드 · 설정 › 하루 정리에서 바꾼다.
//

import Foundation

enum OrganizeConsent: String {
    case notAsked, accepted, declined

    static let key = "organizeConsent"
    /// "정리해 볼까요?" 카드에 답했는지 (한 번만 묻는다)
    static let promptAnsweredKey = "organizePromptAnswered"

    static var current: OrganizeConsent {
        UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .notAsked
    }

    static var isAccepted: Bool { current == .accepted }
}

/// 보내는 것 · 받는 곳 · 보내지 않는 것. DayContext가 실제로 보내는 값과 맞춘다
enum OrganizeDisclosure {
    static let sent = "기록한 글, 사진의 촬영 시각 · 대략적 위치"
    static let receiver = "Anthropic의 Claude"
    static let notSent = "사진 원본, 녹음"

    /// 한 문장 요약 (카드 · 설정용)
    static let sentence = "글과 사진의 촬영 시각 · 대략적 위치를 Anthropic의 Claude로 보내요. 사진 원본과 녹음은 보내지 않아요."
}
