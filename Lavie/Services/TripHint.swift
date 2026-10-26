//
//  TripHint.swift
//  Lavie
//
//  "여행 같은 날"인지 기기 안에서 가늠한다 (여행에 추가 팁을 그런 날에만 띄우려고).
//  둘 중 하나면 여행 같은 날: 글에 여행 단어가 있거나, 장소 · 사진 위치가 평소 기록 위치에서 100km 넘게 떨어짐.
//  평소 위치 = 위치를 0.5°(약 50km) 칸으로 묶었을 때 기록한 날이 가장 많은 칸. 위치 있는 날이 5일 미만이면 거리로는 판단하지 않는다.
//  (장소 수가 아니라 날 수로 센다: 여행 사흘 동안 장소를 많이 남겨도 그곳이 "평소 위치"가 되지 않게)
//

import CoreLocation
import Foundation

enum TripHint {
    static let words = ["여행", "숙소", "호텔", "공항", "비행기", "ktx", "srt", "기차", "리조트", "게스트하우스", "펜션", "에어비앤비"]
    static let farMeters: CLLocationDistance = 100_000
    static let minHomePoints = 5

    static func looksLikeTrip(_ entry: DayEntry, others: [DayEntry]) -> Bool {
        if mentionsTravel(text(of: entry)) { return true }
        guard let home = home(of: others.filter { $0.date != entry.date }) else { return false }
        let homeLocation = CLLocation(latitude: home.latitude, longitude: home.longitude)
        return coordinates(of: entry).contains {
            CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: homeLocation) > farMeters
        }
    }

    static func mentionsTravel(_ text: String) -> Bool {
        let lower = text.lowercased()
        return words.contains { lower.contains($0) }
    }

    /// 기록한 날이 가장 많은 0.5° 칸의 평균 위치
    static func home(of entries: [DayEntry]) -> CLLocationCoordinate2D? {
        var days: [String: Set<Date>] = [:]
        var points: [String: [CLLocationCoordinate2D]] = [:]
        for entry in entries {
            for point in coordinates(of: entry) {
                let cell = "\(Int((point.latitude * 2).rounded())):\(Int((point.longitude * 2).rounded()))"
                days[cell, default: []].insert(entry.date)
                points[cell, default: []].append(point)
            }
        }
        guard Set(days.values.flatMap { $0 }).count >= minHomePoints,
              let busiest = days.max(by: { $0.value.count < $1.value.count })?.key,
              let list = points[busiest], !list.isEmpty
        else { return nil }
        let n = Double(list.count)
        return CLLocationCoordinate2D(latitude: list.map(\.latitude).reduce(0, +) / n,
                                      longitude: list.map(\.longitude).reduce(0, +) / n)
    }

    /// 가장 많이 기록된 0.1° 칸의 평균 위치 (점 기준, 예전 방식)
    static func home(from points: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D? {
        guard points.count >= minHomePoints else { return nil }
        let cells = Dictionary(grouping: points) { "\(Int(($0.latitude * 10).rounded())):\(Int(($0.longitude * 10).rounded()))" }
        guard let busiest = cells.values.max(by: { $0.count < $1.count }) else { return nil }
        let n = Double(busiest.count)
        return CLLocationCoordinate2D(latitude: busiest.map(\.latitude).reduce(0, +) / n,
                                      longitude: busiest.map(\.longitude).reduce(0, +) / n)
    }

    private static func text(of entry: DayEntry) -> String {
        ([entry.summary, entry.pendingInput] + entry.inputs.map(\.text) + entry.blocks.map(\.text))
            .compactMap { $0 }.joined(separator: " ")
    }

    static func coordinates(of entry: DayEntry) -> [CLLocationCoordinate2D] {
        let places = entry.places.compactMap { place -> CLLocationCoordinate2D? in
            guard let lat = place.latitude, let lon = place.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        let photos = entry.photos.compactMap { photo -> CLLocationCoordinate2D? in
            guard let lat = photo.latitude, let lon = photo.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return places + photos
    }
}
