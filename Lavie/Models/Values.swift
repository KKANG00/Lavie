//
//  Values.swift
//  Lavie
//
//  DayEntry · Block 안에 Codable 값으로 저장되는 타입들.
//

import Foundation

/// 하루를 나누는 시간대 5칸 (PRD §4.3)
enum Slot: String, Codable, CaseIterable, Identifiable {
    case morning, lunch, afternoon, dinner, night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "아침시간"
        case .lunch: "점심식사"
        case .afternoon: "오후시간"
        case .dinner: "저녁식사"
        case .night: "밤"
        }
    }

    var shortTitle: String {
        switch self {
        case .morning: "아침"
        case .lunch: "점심"
        case .afternoon: "오후"
        case .dinner: "저녁"
        case .night: "밤"
        }
    }

    var defaultKind: BlockKind {
        self == .lunch || self == .dinner ? .meal : .activity
    }

    var addLabel: String {
        defaultKind == .meal ? "메뉴 추가" : "블록 추가"
    }

    /// 하루 중 분(0~1439) → 시간대. 사진 촬영 시각으로 배치할 때 쓴다.
    static func from(minutes: Int) -> Slot {
        switch minutes {
        case ..<300: .night          // 새벽 5시 전은 전날 밤으로 본다
        case ..<690: .morning        // ~11:30
        case ..<840: .lunch          // ~14:00
        case ..<1050: .afternoon     // ~17:30
        case ..<1260: .dinner        // ~21:00
        default: .night
        }
    }
}

enum BlockKind: String, Codable, CaseIterable {
    case activity, meal

    var title: String { self == .meal ? "식사" : "활동" }
}

/// AI가 만든 값인지, 사용자가 고친 값인지
enum ValueSource: String, Codable {
    case ai, user, api
}

struct Place: Codable, Hashable {
    var name: String
    var latitude: Double?
    var longitude: Double?
    var mapItemId: String?
    /// 지도 검색 후보가 애매하면 false → "확인 필요"
    var confirmed: Bool = true

    var hasCoordinate: Bool { latitude != nil && longitude != nil }
}

struct Person: Codable, Hashable {
    var name: String
}

struct PhotoRef: Codable, Hashable {
    /// PHAsset.localIdentifier. 원본은 복사하지 않는다.
    var localIdentifier: String
    var takenAt: Date
    var latitude: Double?
    var longitude: Double?
}

enum WeatherCondition: String, Codable, CaseIterable {
    case clear, partlyCloudy, cloudy, rain, snow, thunder, fog

    var emoji: String {
        switch self {
        case .clear: "☀️"
        case .partlyCloudy: "⛅️"
        case .cloudy: "☁️"
        case .rain: "🌧️"
        case .snow: "🌨️"
        case .thunder: "⛈️"
        case .fog: "🌫️"
        }
    }

    var label: String {
        switch self {
        case .clear: "맑음"
        case .partlyCloudy: "구름 조금"
        case .cloudy: "흐림"
        case .rain: "비"
        case .snow: "눈"
        case .thunder: "뇌우"
        case .fog: "안개"
        }
    }
}

struct Weather: Codable, Hashable {
    var condition: WeatherCondition
    var tempHigh: Double?
    var tempLow: Double?
    var source: ValueSource
    var locationName: String?
}

/// 하루 기분 (하루 하나)
struct DayMood: Codable, Hashable {
    var emoji: String
    var source: ValueSource
}

/// 그날의 음악. MVP는 말 속 언급 · 직접 입력, v1.1에 Apple Music 연결
struct Song: Codable, Hashable {
    var title: String
    var artist: String?
    var source: ValueSource
    /// Apple Music 카탈로그 ID (v1.1)
    var appleMusicID: String?

    var displayText: String {
        artist.map { "\(title) · \($0)" } ?? title
    }
}

enum InputKind: String, Codable {
    case voice, text
}

struct RawInput: Codable, Hashable, Identifiable {
    var id = UUID()
    var createdAt: Date
    var kind: InputKind
    var text: String
    var audioDuration: TimeInterval?
}

enum MoodPalette {
    static let emojis = ["😊", "😋", "🥰", "😌", "🤩", "😴",
                         "😮‍💨", "🥱", "😐", "😢", "😡", "🤒"]
}
