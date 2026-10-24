//
//  PlaceAddress.swift
//  Lavie
//
//  사진 위치 → 사람이 읽는 주소 · 동네 이름, 그날 사진 위치 묶기. 장소 확인 시트에서 쓴다.
//

import MapKit

enum PlaceAddress {
    /// 좌표의 주소 한 줄 (예: "서울특별시 성동구 성수동2가 289-5"). 못 찾으면 nil
    static func address(for point: GeoPoint) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: point.latitude, longitude: point.longitude)) else {
            return nil
        }
        request.preferredLocale = Locale(identifier: "ko_KR")
        let item = try? await request.mapItems.first
        return item?.address?.fullAddress ?? item?.address?.shortAddress
    }

    /// 검색에 붙일 동네 이름: 주소에서 "…동" (성수동2가 → 성수동), 없으면 읍 · 면 · 구 · 시
    nonisolated static func neighborhood(in address: String) -> String? {
        let tokens = address.split(whereSeparator: \.isWhitespace).map(String.init)
        if let dong = tokens.first(where: { $0.range(of: #"^.+동(\d+가)?$"#, options: .regularExpression) != nil }) {
            return dong.replacingOccurrences(of: #"\d+가$"#, with: "", options: .regularExpression)
        }
        return tokens.last(where: { ["읍", "면", "구", "시"].contains(String($0.suffix(1))) && $0.count > 1 })
    }

    /// 검색어: 이름에 동네가 없으면 앞에 붙인다 ("카페" → "성수동 카페"). 네이버는 위치로 좁히는 옵션이 없다
    nonisolated static func query(_ name: String, near neighborhood: String?) -> String {
        guard let neighborhood, !name.contains(neighborhood) else { return name }
        return "\(neighborhood) \(name)"
    }

    /// 그날 다른 사진들의 위치를 가까운 것끼리(radius 미터) 묶는다. 시간순, 묶음마다 첫 · 마지막 시각
    nonisolated static func clusters(_ photos: [PhotoRef], radius: Double = 150) -> [(point: GeoPoint, first: Date, last: Date, count: Int)] {
        var groups: [(points: [GeoPoint], first: Date, last: Date)] = []
        for photo in photos.sorted(by: { $0.takenAt < $1.takenAt }) {
            guard let point = photo.point else { continue }
            if let index = groups.firstIndex(where: { group in
                PlaceGeo.centroid(group.points).map { $0.distance(to: point) <= radius } ?? false
            }) {
                groups[index].points.append(point)
                groups[index].last = max(groups[index].last, photo.takenAt)
            } else {
                groups.append(([point], photo.takenAt, photo.takenAt))
            }
        }
        return groups.compactMap { group in
            PlaceGeo.centroid(group.points).map { ($0, group.first, group.last, group.points.count) }
        }
    }
}
