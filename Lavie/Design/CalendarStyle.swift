//
//  CalendarStyle.swift
//  Lavie
//
//  모아보기 달력의 사용자 색: 여행 띠 · 오늘 테두리. 설정에서 고른다(AppStorage, 0xRRGGBB).
//  선택 테두리(Duo 펼침에서 고른 날)는 검정 고정.
//

import SwiftUI

enum CalendarStyle {
    static let tripBandKey = "calendarTripBandColor"
    static let todayBorderKey = "calendarTodayBorderColor"

    /// 기본: 여행 띠는 하늘색, 오늘 테두리는 분홍
    static let defaultTripBand = 0x8CC8EC
    static let defaultTodayBorder = 0xE48FB1

    /// 설정에서 고를 수 있는 색
    static let choices: [(name: String, hex: Int)] = [
        ("빨강", 0xD9483B),
        ("검정", 0x1F1F1D),
        ("하늘", 0x8CC8EC),
        ("파랑", 0x2F6FAE),
        ("초록", 0x5FA77A),
        ("노랑", 0xE2B53E),
        ("주황", 0xE07A4A),
        ("분홍", 0xE48FB1),
        ("보라", 0x8E7CC3),
    ]

    static func color(_ hex: Int) -> Color { Color(hex: UInt32(hex)) }
}
