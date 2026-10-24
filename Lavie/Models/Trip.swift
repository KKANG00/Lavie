//
//  Trip.swift
//  Lavie
//
//  여행은 DayEntry를 날짜 범위로만 참조한다(관계 없음). 여행을 지워도 하루 기록은 남는다.
//

import Foundation
import SwiftData

@Model
final class Trip {
    var id: UUID = UUID()
    var title: String = ""
    var emoji: String?
    /// 시작일 0시
    var startDate: Date = Date.distantPast
    /// 종료일 0시 (포함)
    var endDate: Date = Date.distantPast
    var createdAt: Date = Date.distantPast

    init(title: String, emoji: String? = nil, startDate: Date, endDate: Date) {
        self.id = UUID()
        self.title = title
        self.emoji = emoji
        self.startDate = startDate.startOfDay
        self.endDate = endDate.startOfDay
        self.createdAt = .now
    }

    func contains(_ date: Date) -> Bool {
        let day = date.startOfDay
        return startDate <= day && day <= endDate
    }

    /// 1부터 시작하는 여행 n일째
    func dayNumber(of date: Date) -> Int? {
        guard contains(date) else { return nil }
        return Calendar.current.dateComponents([.day], from: startDate, to: date.startOfDay).day! + 1
    }

    var dayCount: Int {
        Calendar.current.dateComponents([.day], from: startDate, to: endDate).day! + 1
    }

    var days: [Date] {
        (0..<dayCount).map { startDate.adding(days: $0) }
    }

    /// "2박 3일" · "당일치기"
    var durationText: String {
        dayCount == 1 ? "당일치기" : "\(dayCount - 1)박 \(dayCount)일"
    }

    var rangeText: String {
        let sameYear = Calendar.current.isDate(startDate, equalTo: endDate, toGranularity: .year)
        let end = endDate.koString(sameYear ? "M.d" : "yyyy.M.d")
        return "\(startDate.koString("yyyy.M.d")) – \(end)"
    }

    var displayEmoji: String { emoji ?? "✈️" }

    func overlaps(start: Date, end: Date) -> Bool {
        startDate <= end.startOfDay && start.startOfDay <= endDate
    }

    enum Phase: Int, Comparable {
        case ongoing, upcoming, past
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }

        var title: String {
            switch self {
            case .ongoing: "진행 중"
            case .upcoming: "예정"
            case .past: "지난 여행"
            }
        }
    }

    func phase(today: Date = .now) -> Phase {
        if contains(today) { return .ongoing }
        return startDate > today ? .upcoming : .past
    }
}
