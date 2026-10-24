//
//  Theme.swift
//  Lavie
//
//  디자인 시안(https://claude.ai/artifact/NqvzigrHsLWEE81uBaWjJw)의 색 · 폰트 토큰.
//

import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Theme {
    // 바탕 · 글자
    static let background = Color(hex: 0xFAFAF8)
    static let card = Color.white
    static let border = Color(hex: 0xE7E6E1)
    static let ink = Color(hex: 0x1F1F1D)
    static let ink2 = Color(hex: 0x4A4A45)
    static let muted = Color(hex: 0x6B6B66)
    static let chip = Color(hex: 0xF2F1EC)
    static let segment = Color(hex: 0xEFEEEA)
    static let accent = Color(hex: 0x2F6FAE)
    static let record = Color(hex: 0xB4532A)
    /// 정리 상태 카드 색: 실패(우리 쪽) · 안내(입력 문제 · 오늘 정리 끝) · 연결 대기
    static let noticeFail = Color(hex: 0xB4532A)
    static let noticeWarn = Color(hex: 0x9A6A00)
    static let noticeWait = Color(hex: 0x2A5D90)
    /// 꺼진 스위치 · 쪽 표시 점
    static let line = Color(hex: 0xD9D6CF)

    // 개체 하이라이트 (장소 · 음식 · 사람)
    static let placeBg = Color(hex: 0xDCE8F5), placeFg = Color(hex: 0x1E4A75)
    static let foodBg = Color(hex: 0xF6E6B4), foodFg = Color(hex: 0x5E4300)
    static let personBg = Color(hex: 0xE2DCF2), personFg = Color(hex: 0x43357A)
    static let musicBg = Color(hex: 0xF5DDE6), musicFg = Color(hex: 0x7A2E4A)

    /// 여행 · 여행 Day 구분 색
    static let tripColors: [Color] = [
        Color(hex: 0x2F6FAE), Color(hex: 0xB4532A), Color(hex: 0x2E7D4F),
        Color(hex: 0x54448F), Color(hex: 0xC08A00),
    ]

    static func tripColor(_ trip: Trip) -> Color {
        tripColors[Int(trip.id.uuid.0) % tripColors.count]
    }

    static func dayColor(_ index: Int) -> Color {
        tripColors[index % tripColors.count]
    }

    /// 아침 → 밤 다섯 점 (온보딩 그림 · 정리해 볼까요? 카드)
    static let dayDots: [Color] = [
        Slot.morning.ink, Color(hex: 0xC08A00), Color(hex: 0x2E7D4F), record, Slot.night.ink,
    ]

    static let radius: CGFloat = 14
}

extension Slot {
    /// 시간대 파스텔 바탕
    var tint: Color {
        switch self {
        case .morning: Color(hex: 0xEEF4FA)
        case .lunch: Color(hex: 0xFBF3DB)
        case .afternoon: Color(hex: 0xEDF5EF)
        case .dinner: Color(hex: 0xFCEFE8)
        case .night: Color(hex: 0xF1EEF8)
        }
    }

    /// 시간대 진한 글자/점 색
    var ink: Color {
        switch self {
        case .morning: Color(hex: 0x2A5D90)
        case .lunch: Color(hex: 0x7A5600)
        case .afternoon: Color(hex: 0x2B6B45)
        case .dinner: Color(hex: 0x9A4520)
        case .night: Color(hex: 0x54448F)
        }
    }
}

/// 본문 IBM Plex Sans KR, 시간 · 태그 IBM Plex Mono.
/// 폰트 파일은 Design/Fonts(OFL), Config/Info.plist의 UIAppFonts로 등록. 못 찾으면 시스템 폰트로 대체한다.
enum LVFont {
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name = "IBMPlexSansKR-\(suffix(weight))"
        return UIFont(name: name, size: size) != nil
            ? .custom(name, size: size)
            : .system(size: size, weight: weight)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name = "IBMPlexMono-\(weight == .regular ? "Regular" : "Medium")"
        return UIFont(name: name, size: size) != nil
            ? .custom(name, size: size)
            : .system(size: size, weight: weight, design: .monospaced)
    }

    private static func suffix(_ weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: "Bold"
        case .semibold: "SemiBold"
        case .medium: "Medium"
        default: "Regular"
        }
    }
}
