//
//  SummaryTone.swift
//  Lavie
//
//  하루요약 말투. 설정에서 고르고, 정리할 때 프롬프트에 한 줄로 붙인다(DayContext.make).
//  블록 text에는 적용하지 않는다. 바꾸면 다음 정리부터 적용된다.
//

import Foundation

enum SummaryTone: String, CaseIterable, Identifiable {
    case plain, dayTitle, memo, friend, warm

    static let key = "summaryTone"
    static let `default` = SummaryTone.dayTitle

    var id: String { rawValue }

    /// 지금 설정된 말투 (없거나 모르는 값이면 기본)
    static var current: SummaryTone {
        UserDefaults.standard.string(forKey: key).flatMap(SummaryTone.init(rawValue:)) ?? .default
    }

    /// 설정에 보이는 이름
    var name: String {
        switch self {
        case .plain: "담백하게"
        case .dayTitle: "한 줄 제목처럼"
        case .memo: "메모하듯"
        case .friend: "친구에게 말하듯"
        case .warm: "다정하게"
        }
    }

    /// 고르기 전에 차이를 보여주는 예문 (프롬프트 예시와 같다)
    var example: String {
        switch self {
        case .plain: "늦잠 자고 산책한 뒤 친구와 파스타를 먹었다."
        case .dayTitle: "늦잠 자고 산책하고 친구랑 파스타 먹은 느긋한 날"
        case .memo: "늦잠, 산책, 친구랑 파스타. 느긋했음"
        case .friend: "늦잠 자고 산책했지! 친구랑 파스타도 먹고 느긋했어"
        case .warm: "늦잠 자고 산책했어요. 친구와 파스타를 먹은 느긋한 하루예요"
        }
    }

    /// 모델에 주는 한 줄 지시 (문장 끝을 정확히)
    var instruction: String {
        switch self {
        case .plain: "담백한 글말. 과거형 평서문 '~했다'로 끝낸다"
        case .dayTitle: "제목 같은 한 줄. 명사형으로 '~한 날'로 끝내고 마침표는 찍지 않는다"
        case .memo: "짧게 끊은 메모. 쉼표로 나열하고 문장은 '~함' '~음'으로 끝낸다"
        case .friend: "친구에게 말하는 반말. '~했어' '~했지'로 끝낸다(존댓말 · '~했다' 금지)"
        case .warm: "부드러운 해요체. '~했어요' '~예요'로 끝낸다"
        }
    }

    /// DayContext 프롬프트에 붙는 줄
    var promptLine: String {
        "[요약 말투] summary에만 적용(블록 text는 그대로): \(instruction). 예) \(example)"
    }
}
