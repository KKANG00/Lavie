//
//  DayTips.swift
//  Lavie
//
//  하루 보기 팁(TipKit). 한 번 닫거나 써 보면 다시 안 뜬다.
//

import SwiftUI
import TipKit

/// 온보딩 직후 빈 날의 기록하기 버튼
struct FirstRecordTip: Tip {
    @Parameter static var onboardingDone: Bool = false

    var title: Text { Text("여기를 눌러 첫 하루를 남겨 보세요") }
    var message: Text? { Text("글로 쓰기가 기본이에요. 말하기로 바꿀 수도 있어요.") }
    var image: Image? { Image(systemName: "square.and.pencil") }
    /// 온보딩 바로 다음이라 하루 한 번 제한을 받지 않는다
    var options: [any TipOption] { [Tip.IgnoresDisplayFrequency(true)] }

    var rules: [Rule] {
        #Rule(Self.$onboardingDone) { $0 == true }
    }
}

/// 첫 기록이 생긴 뒤 "…" 버튼: 여행에 추가를 알려 준다
struct MoreMenuTip: Tip {
    @Parameter static var hasRecord: Bool = false

    var title: Text { Text("여행에 추가") }
    var message: Text? { Text("여기서 이날을 여행에 넣을 수 있어요.") }
    var image: Image? { Image(systemName: "suitcase") }

    var rules: [Rule] {
        #Rule(Self.$hasRecord) { $0 == true }
    }
}

/// 여행 팁이 닫힌 다음: 하루 요약 카드의 "특별한 날이었나요?"
struct SpecialDayTip: Tip {
    @Parameter static var afterTripTip: Bool = false

    var title: Text { Text("특별한 날") }
    var message: Text? { Text("공연 · 기념일 같은 날은 여기서 표시해 두세요. 모아보기에서 따로 모아 볼 수 있어요.") }
    var image: Image? { Image(systemName: "sparkles") }

    var rules: [Rule] {
        #Rule(Self.$afterTripTip) { $0 == true }
    }
}

/// 확인 안 된 장소("?")가 처음 생겼을 때: 그 장소 칩
struct PlaceConfirmTip: Tip {
    var title: Text { Text("장소 확인") }
    var message: Text? { Text("장소를 누르면 맞는 곳을 고르거나 지도에서 뺄 수 있어요.") }
    var image: Image? { Image(systemName: "mappin.and.ellipse") }
}

/// 기록이 3일 이상 쌓였거나 특별한 날을 표시했을 때: "…" 버튼 (여행 팁 다음)
struct ShareCardTip: Tip {
    /// 기록한 날 3일 이상 또는 특별한 날 표시 (규칙은 AND라 앱에서 OR로 계산해 넣는다)
    @Parameter static var isEligible: Bool = false

    var title: Text { Text("공유 카드") }
    var message: Text? { Text("하루를 카드로 만들어 공유해 보세요.") }
    var image: Image? { Image(systemName: "square.and.arrow.up") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}
