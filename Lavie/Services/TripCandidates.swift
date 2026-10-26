//
//  TripCandidates.swift
//  Lavie
//
//  여행 후보: 아직 여행에 안 묶인 "여행 같은 날"(TripHint)이 하루 이상 이어진 구간.
//  여행 만들기(기록된 날에서 고르기) · 빈 여행 탭(자동 제안)에 쓴다. 모두 기기 안에서만 계산한다.
//

import CoreLocation
import Foundation
import SwiftData

struct TripCandidate: Identifiable, Equatable {
    struct Day: Identifiable, Equatable {
        let date: Date
        let summary: String
        /// 왜 여행 같은지: "집에서 325km" · "'여행' 언급" · "사진 6장"
        let reasons: [String]
        var id: Date { date }
    }

    let days: [Day]
    var id: Date { days.first?.date ?? .distantPast }
    var start: Date { days.first?.date ?? .now }
    var end: Date { days.last?.date ?? .now }
    var dayCount: Int { days.count }
    var durationText: String { dayCount == 1 ? "당일치기" : "\(dayCount - 1)박 \(dayCount)일" }
    /// 추천 이름: 가장 먼 장소 이름 + 기간 ("강릉역" → "강릉")
    let placeName: String?
    var suggestedTitle: String { [placeName, durationText].compactMap { $0 }.joined(separator: " ") }
}

enum TripCandidates {
    /// 이 날보다 오래된 날은 후보로 보지 않는다
    static let lookbackDays = 120
    /// "아니에요"로 넘긴 후보 (첫 날 키)
    static let dismissedKey = "dismissedTripCandidates"

    static func find(entries: [DayEntry], trips: [Trip], now: Date = .now, defaults: UserDefaults = .standard) -> [TripCandidate] {
        let recorded = entries.filter { !$0.blocks.isEmpty && !$0.isDeleted }
        let since = now.startOfDay.adding(days: -lookbackDays)
        let home = TripHint.home(of: recorded).map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        let dismissed = Set(defaults.stringArray(forKey: dismissedKey) ?? [])

        let tripLike = recorded
            .filter { entry in entry.date >= since && !trips.contains(where: { $0.contains(entry.date) }) }
            .filter { TripHint.looksLikeTrip($0, others: recorded) }
            .sorted { $0.date < $1.date }

        // 하루씩 이어진 날끼리 묶는다. 여행 같은 날 사이에 하루가 끼어 있으면(기록이 있으면) 그날도 넣는다
        let byDate = Dictionary(recorded.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        var groups: [[DayEntry]] = []
        for entry in tripLike {
            if let last = groups.last?.last, last.date.adding(days: 1) == entry.date {
                groups[groups.count - 1].append(entry)
            } else if let last = groups.last?.last, last.date.adding(days: 2) == entry.date,
                      let middle = byDate[last.date.adding(days: 1)],
                      !trips.contains(where: { $0.contains(middle.date) }) {
                groups[groups.count - 1].append(contentsOf: [middle, entry])
            } else {
                groups.append([entry])
            }
        }
        return groups
            .filter { !dismissed.contains(OrganizeUsage.dayKey($0[0].date)) }
            .map { group in
                var farthest: (name: String, meters: Double)?
                let days = group.map { entry -> TripCandidate.Day in
                    var reasons: [String] = []
                    if let home {
                        let far = entry.places.compactMap { place -> (String, Double)? in
                            guard let lat = place.latitude, let lon = place.longitude else { return nil }
                            return (place.name, CLLocation(latitude: lat, longitude: lon).distance(from: home))
                        }.max { $0.1 < $1.1 }
                        if let far, far.1 > TripHint.farMeters {
                            reasons.append("집에서 \(Int(far.1 / 1000))km")
                            if far.1 > (farthest?.meters ?? 0) { farthest = far }
                        }
                    }
                    let text = ([entry.summary] + entry.inputs.map(\.text) + entry.blocks.map(\.text)).compactMap { $0 }.joined(separator: " ")
                    if let word = TripHint.words.first(where: { text.lowercased().contains($0) }) {
                        reasons.append("'\(word)' 언급")
                    }
                    if !entry.photos.isEmpty { reasons.append("사진 \(entry.photos.count)장") }
                    return .init(date: entry.date, summary: entry.summary ?? entry.orderedBlocks.first?.text ?? "", reasons: reasons)
                }
                // 이름은 첫날 첫 장소로 ("강릉역" → "강릉"), 없으면 가장 먼 곳
                let firstPlace = group.first?.places.first?.name
                return TripCandidate(days: days, placeName: shortPlace(firstPlace ?? farthest?.name))
            }
            .reversed()
    }

    static func dismiss(_ candidate: TripCandidate, defaults: UserDefaults = .standard) {
        var list = defaults.stringArray(forKey: dismissedKey) ?? []
        list.append(OrganizeUsage.dayKey(candidate.start))
        defaults.set(list, forKey: dismissedKey)
    }

    /// "강릉역" → "강릉", "해운대해수욕장" → "해운대" (흔한 끝말을 뗀다)
    static func shortPlace(_ name: String?) -> String? {
        guard var name, !name.isEmpty else { return nil }
        for suffix in ["해수욕장", "해변", "공항", "시장", "역", "공원"] where name.hasSuffix(suffix) && name.count > suffix.count + 1 {
            name = String(name.dropLast(suffix.count))
            break
        }
        return name.split(separator: " ").first.map(String.init)
    }
}
