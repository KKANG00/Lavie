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

    /// 밝은 화면 · 어두운 화면 색 (시스템 화면 모드를 따른다)
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Theme {
    // 바탕 · 글자
    static let background = Color(light: 0xFAFAF8, dark: 0x121211)
    static let card = Color(light: 0xFFFFFF, dark: 0x1D1D1B)
    static let border = Color(light: 0xE7E6E1, dark: 0x302F2B)
    static let ink = Color(light: 0x1F1F1D, dark: 0xF1F0EB)
    /// 진한(ink) 바탕 위 글자: 밝은 화면은 흰색, 어두운 화면은 거의 검정
    static let onInk = Color(light: 0xFFFFFF, dark: 0x1A1A18)
    static let ink2 = Color(light: 0x4A4A45, dark: 0xC9C7BF)
    static let muted = Color(light: 0x6B6B66, dark: 0x9C9A92)
    static let chip = Color(light: 0xF2F1EC, dark: 0x282724)
    static let segment = Color(light: 0xEFEEEA, dark: 0x2A2926)
    static let accent = Color(light: 0x2F6FAE, dark: 0x79AEE3)
    static let record = Color(light: 0xB4532A, dark: 0xE48A5E)
    /// 정리 상태 카드 색: 실패(우리 쪽) · 안내(입력 문제 · 오늘 정리 끝) · 연결 대기
    static let noticeFail = Color(light: 0xB4532A, dark: 0xE48A5E)
    static let noticeWarn = Color(light: 0x9A6A00, dark: 0xE2B53E)
    static let noticeWait = Color(light: 0x2A5D90, dark: 0x79AEE3)
    /// 꺼진 스위치 · 쪽 표시 점
    static let line = Color(light: 0xD9D6CF, dark: 0x3C3B37)

    // 개체 하이라이트 (장소 · 음식 · 사람)
    static let placeBg = Color(light: 0xDCE8F5, dark: 0x1E3348), placeFg = Color(light: 0x1E4A75, dark: 0xB4D2F0)
    static let foodBg = Color(light: 0xF6E6B4, dark: 0x3E3214), foodFg = Color(light: 0x5E4300, dark: 0xF0D58A)
    static let personBg = Color(light: 0xE2DCF2, dark: 0x2E2747), personFg = Color(light: 0x43357A, dark: 0xCFC3F2)
    static let musicBg = Color(light: 0xF5DDE6, dark: 0x45222F), musicFg = Color(light: 0x7A2E4A, dark: 0xF2B9CC)

    /// 여행 · 여행 Day 구분 색
    static let tripColors: [Color] = [
        Color(light: 0x2F6FAE, dark: 0x79AEE3), Color(light: 0xB4532A, dark: 0xE48A5E), Color(light: 0x2E7D4F, dark: 0x6FC291),
        Color(light: 0x54448F, dark: 0xA898E0), Color(light: 0xC08A00, dark: 0xE2B53E),
    ]

    static func tripColor(_ trip: Trip) -> Color {
        tripColors[Int(trip.id.uuid.0) % tripColors.count]
    }

    static func dayColor(_ index: Int) -> Color {
        tripColors[index % tripColors.count]
    }

    /// 아침 → 밤 다섯 점 (온보딩 그림 · 정리해 볼까요? 카드)
    static let dayDots: [Color] = [
        Slot.morning.ink, Color(light: 0xC08A00, dark: 0xE2B53E), Color(light: 0x2E7D4F, dark: 0x6FC291), record, Slot.night.ink,
    ]

    static let radius: CGFloat = 14
}

extension Slot {
    /// 시간대 파스텔 바탕
    var tint: Color {
        switch self {
        case .morning: Color(light: 0xEEF4FA, dark: 0x18222D)
        case .lunch: Color(light: 0xFBF3DB, dark: 0x2A2415)
        case .afternoon: Color(light: 0xEDF5EF, dark: 0x17261C)
        case .dinner: Color(light: 0xFCEFE8, dark: 0x2D1E17)
        case .night: Color(light: 0xF1EEF8, dark: 0x221D2D)
        }
    }

    /// 시간대 진한 글자/점 색
    var ink: Color {
        switch self {
        case .morning: Color(light: 0x2A5D90, dark: 0x86B6E6)
        case .lunch: Color(light: 0x7A5600, dark: 0xE2B954)
        case .afternoon: Color(light: 0x2B6B45, dark: 0x7CC79A)
        case .dinner: Color(light: 0x9A4520, dark: 0xEC9874)
        case .night: Color(light: 0x54448F, dark: 0xB3A5EA)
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
