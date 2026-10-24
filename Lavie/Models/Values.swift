//
//  Values.swift
//  Lavie
//
//  DayEntry · Block 안에 Codable 값으로 저장되는 타입들.
//

import Foundation

/// 하루를 나누는 시간대 5칸 (PRD §4.3)
nonisolated enum Slot: String, Codable, CaseIterable, Identifiable {
    case morning, lunch, afternoon, dinner, night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "아침"
        case .lunch: "점심식사"
        case .afternoon: "오후"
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

nonisolated enum BlockKind: String, Codable, CaseIterable {
    case activity, meal

    var title: String { self == .meal ? "식사" : "활동" }
}

/// AI가 만든 값인지, 사용자가 고친 값인지
nonisolated enum ValueSource: String, Codable {
    case ai, user, api
}

nonisolated struct Place: Codable, Hashable {
    var name: String
    var latitude: Double?
    var longitude: Double?
    var mapItemId: String?
    /// 지도 검색 후보가 애매하면 false → "확인 필요"
    var confirmed: Bool = true
    // 아래는 나중에 더한 값이라 옵셔널 (예전 기록도 그대로 읽힌다)
    /// 사용자가 "지도에서 빼기"를 했으면 true. 좌표 없음 · 핀 없음 · 다시 찾지 않는다
    var noMapLink: Bool?
    /// 이름으로 찾아봤는지 (못 찾아도 반복 검색하지 않도록)
    var searched: Bool?
    /// 블록 사진의 촬영 위치로 정한 좌표인지
    var fromPhotos: Bool?
    /// 고른 후보의 주소 (확인 시트에 보여 준다)
    var address: String?

    var hasCoordinate: Bool { latitude != nil && longitude != nil }

    var isOffMap: Bool { noMapLink == true }

    /// 확인 시트를 거쳐야 하는 장소: 지도에서 빼지 않았고 아직 확인 안 됨
    var needsConfirmation: Bool { !isOffMap && !confirmed }

    /// 좌표를 찾아야 하는 장소: 지도에서 빼지 않았고, 좌표가 없고, 아직 찾아보지 않음
    var needsLookup: Bool { !isOffMap && !hasCoordinate && searched != true }

    /// 지도에서 빼기: 좌표를 지우고 다시 찾지 않는다
    mutating func removeFromMap() {
        latitude = nil
        longitude = nil
        mapItemId = nil
        address = nil
        fromPhotos = nil
        noMapLink = true
        confirmed = true
    }

    /// 사용자가 고른 위치로 확정한다 (이름은 기록 그대로 둔다)
    mutating func confirm(latitude: Double, longitude: Double, mapItemId: String?, address: String?, fromPhotos: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.mapItemId = mapItemId
        self.address = address
        self.fromPhotos = fromPhotos ? true : nil
        noMapLink = nil
        confirmed = true
    }
}

nonisolated struct Person: Codable, Hashable {
    var name: String
}

nonisolated struct PhotoRef: Codable, Hashable {
    /// PHAsset.localIdentifier. 원본은 복사하지 않는다.
    var localIdentifier: String
    var takenAt: Date
    var latitude: Double?
    var longitude: Double?
    /// 작은 썸네일(JPEG). 사진첩에서 원본이 지워져도 기록에 남도록
    var thumbnail: Data?
}

nonisolated enum WeatherCondition: String, Codable, CaseIterable {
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

nonisolated struct Weather: Codable, Hashable {
    var condition: WeatherCondition
    var tempHigh: Double?
    var tempLow: Double?
    var source: ValueSource
    var locationName: String?
}

/// 하루 기분 (하루 하나)
nonisolated struct DayMood: Codable, Hashable {
    var emoji: String
    var source: ValueSource
}

/// 그날의 음악. MVP는 말 속 언급 · 직접 입력, v1.1에 Apple Music 연결
nonisolated struct Song: Codable, Hashable {
    var title: String
    var artist: String?
    var source: ValueSource
    /// Apple Music 카탈로그 ID (v1.1)
    var appleMusicID: String?
    /// 앨범아트 (iTunes 검색)
    var artworkURL: URL?
    /// Apple Music에서 듣기 링크
    var trackURL: URL?
    /// 앨범아트 검색을 이미 했는지 (못 찾아도 반복 검색하지 않도록)
    var artworkSearched: Bool?

    var displayText: String {
        artist.map { "\(title) · \($0)" } ?? title
    }
}

/// 특별한 날 종류 (PRD §4.6.2)
nonisolated enum SpecialKind: String, Codable, CaseIterable {
    case concert, exhibition, sports, anniversary, first, other

    var label: String {
        switch self {
        case .concert: "공연"
        case .exhibition: "전시"
        case .sports: "경기"
        case .anniversary: "기념일"
        case .first: "처음 해본 일"
        case .other: "기타"
        }
    }

    var emoji: String {
        switch self {
        case .concert: "🎤"
        case .exhibition: "🖼️"
        case .sports: "🏟️"
        case .anniversary: "🎂"
        case .first: "🌱"
        case .other: "✨"
        }
    }

    /// 이모지 줄처럼 좁은 곳에 쓰는 짧은 이름
    var shortLabel: String {
        self == .first ? "처음" : label
    }

    /// AI 제안 카드 질문: "공연이었나요?"
    var question: String {
        switch self {
        case .concert: "공연이었나요?"
        case .exhibition: "전시였나요?"
        case .sports: "경기였나요?"
        case .anniversary: "기념일이었나요?"
        case .first: "처음 해본 일이었나요?"
        case .other: "특별한 날이었나요?"
        }
    }
}

/// 사용자가 별을 찍은 날. 제목은 선택("데이식스 콘서트")
nonisolated struct SpecialDay: Codable, Hashable {
    var kind: SpecialKind
    var title: String?

    var displayText: String {
        title.map { "\(kind.label) · \($0)" } ?? kind.label
    }
}

nonisolated enum InputKind: String, Codable {
    case voice, text
}

nonisolated struct RawInput: Codable, Hashable, Identifiable {
    var id = UUID()
    var createdAt: Date
    var kind: InputKind
    var text: String
    var audioDuration: TimeInterval?
}

nonisolated enum MoodPalette {
    static let emojis = ["😊", "😋", "🥰", "😌", "🤩", "😴",
                         "😮‍💨", "🥱", "😐", "😢", "😡", "🤒"]
}
