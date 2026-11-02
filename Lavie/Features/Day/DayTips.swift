//
//  DayTips.swift
//  Lavie
//
//  하루 보기 팁(TipKit). 팁마다 한 번만 보인다(바깥을 눌러 닫아도). 써 보면 바로 끝난다.
//

import SwiftUI
import TipKit

/// 온보딩 직후 빈 날의 기록하기 버튼
struct FirstRecordTip: Tip {
    @Parameter static var onboardingDone: Bool = false

    var title: Text { Text("여기를 눌러 첫 하루를 남겨 보세요") }
    var message: Text? { Text("친구한테 말하듯 쓰거나 말하면 돼요.") }
    var image: Image? { Image(systemName: "square.and.pencil") }
    /// 온보딩 바로 다음이라 하루 한 번 제한을 받지 않는다
    var options: [any TipOption] { [Tip.IgnoresDisplayFrequency(true), Tip.MaxDisplayCount(1)] }

    var rules: [Rule] {
        #Rule(Self.$onboardingDone) { $0 == true }
    }
}

/// 여행 같은 날(TripHint)의 "…" 버튼: 여행에 추가를 알려 준다. 어느 날에 띄울지는 DayScreen이 고른다
struct MoreMenuTip: Tip {
    var title: Text { Text("여행 중이었나요?") }
    var message: Text? { Text("여기서 이날을 여행으로 묶을 수 있어요.") }
    var image: Image? { Image(systemName: "suitcase") }
    var options: [any TipOption] { [Tip.MaxDisplayCount(1)] }
}

/// 기록한 날이 이틀 이상일 때: 하루 요약 카드의 "특별한 날이었나요?"
struct SpecialDayTip: Tip {
    @Parameter static var recordedDays: Int = 0

    var title: Text { Text("특별한 날") }
    var message: Text? { Text("공연 · 기념일 같은 날은 여기서 표시해 두세요. 모아보기에서 따로 모아 볼 수 있어요.") }
    var image: Image? { Image(systemName: "sparkles") }
    var options: [any TipOption] { [Tip.MaxDisplayCount(1)] }

    var rules: [Rule] {
        #Rule(Self.$recordedDays) { $0 >= 2 }
    }
}

/// 확인 안 된 장소("?")가 처음 생겼을 때: 그 장소 칩
struct PlaceConfirmTip: Tip {
    var title: Text { Text("장소 확인") }
    var message: Text? { Text("장소를 누르면 맞는 곳을 고르거나 지도에서 뺄 수 있어요.") }
    var image: Image? { Image(systemName: "mappin.and.ellipse") }
    var options: [any TipOption] { [Tip.MaxDisplayCount(1)] }
}

/// 기록이 3일 이상 쌓였거나 특별한 날을 표시했을 때: "…" 버튼 (그날 여행 팁이 없을 때)
struct ShareCardTip: Tip {
    /// 기록한 날 3일 이상 또는 특별한 날 표시 (규칙은 AND라 앱에서 OR로 계산해 넣는다)
    @Parameter static var isEligible: Bool = false

    var title: Text { Text("하루 카드 (베타)") }
    var message: Text? { Text("하루를 카드로 만들어 공유해 보세요.") }
    var image: Image? { Image(systemName: "square.and.arrow.up") }
    var options: [any TipOption] { [Tip.MaxDisplayCount(1)] }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}

/// 첫 하루요약이 생긴 뒤: 하루요약 문장. 말투를 바꿀 수 있다고 알려 주고 바로 고르게 한다
struct SummaryToneTip: Tip {
    @Parameter static var hasSummary: Bool = false

    static let changeActionID = "changeTone"

    var title: Text { Text("하루요약 말투") }
    var message: Text? { Text("요약 말투를 고를 수 있어요. 설정에서 바꿀 수 있어요.") }
    var image: Image? { Image(systemName: "text.quote") }
    var actions: [Action] { [Action(id: Self.changeActionID, title: "말투 고르기")] }
    var options: [any TipOption] { [Tip.MaxDisplayCount(1)] }

    var rules: [Rule] {
        #Rule(Self.$hasSummary) { $0 == true }
    }
}
