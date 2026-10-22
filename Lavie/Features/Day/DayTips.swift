//
//  DayTips.swift
//  Lavie
//
//  하루 보기 팁(TipKit). 한 번 닫거나 써 보면 다시 안 뜬다.
//

import SwiftUI
import TipKit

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
