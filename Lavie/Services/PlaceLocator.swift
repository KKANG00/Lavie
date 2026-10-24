//
//  PlaceLocator.swift
//  Lavie
//
//  기록 속 장소에 좌표를 붙인다.
//  ① 블록 사진의 촬영 위치: 믿을 만하니 바로 확정 (사용자가 바꿀 수 있다)
//  ② 장소 이름 지도 검색(네이버 → 없으면 MKLocalSearch, NaverPlaceSearch.swift): 틀릴 수 있어 후보로만 두고 "확인 필요"
//  검색은 그날 다른 장소 · 사진 위치 근처로 좁힌다. 한 번에 하나씩, 조금씩 쉬면서, 한 번에 몇 개까지만.
//  오프라인이거나 검색이 막히면 조용히 멈췄다가 다음에(정리 후 · 지도를 볼 때) 다시 한다.
//  "지도에서 빼기"한 장소는 다시 찾지 않는다.
//

import CoreLocation
import MapKit
import SwiftData

/// 위도 · 경도 한 점
nonisolated struct GeoPoint: Hashable, Sendable {
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }

    /// 미터
    func distance(to other: GeoPoint) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

extension Place {
    nonisolated var point: GeoPoint? {
        guard let latitude, let longitude else { return nil }
        return GeoPoint(latitude: latitude, longitude: longitude)
    }
}

extension PhotoRef {
    nonisolated var point: GeoPoint? {
        guard let latitude, let longitude else { return nil }
        return GeoPoint(latitude: latitude, longitude: longitude)
    }
}

/// 지도 검색 후보 하나
nonisolated struct PlaceCandidate: Hashable, Sendable, Identifiable {
    var name: String
    var address: String?
    var latitude: Double
    var longitude: Double
    var mapItemId: String?
    /// 업종 (네이버 검색 결과에만, 예: "카페,디저트>카페")
    var category: String? = nil

    var id: String { mapItemId ?? "\(latitude),\(longitude)" }
    var point: GeoPoint { GeoPoint(latitude: latitude, longitude: longitude) }
}

/// 좌표 고르기 (순수 계산)
nonisolated enum PlaceGeo {
    /// 사진들이 이 거리 안에 모여 있으면 가운데를, 아니면 블록 시각에 가장 가까운 사진을 쓴다
    static let clusterRadius: Double = 300
    /// 기준점에서 이보다 먼 후보는 (가까운 후보가 있으면) 뺀다
    static let maxBiasDistance: Double = 100_000

    static func centroid(_ points: [GeoPoint]) -> GeoPoint? {
        guard !points.isEmpty else { return nil }
        let n = Double(points.count)
        return GeoPoint(
            latitude: points.map(\.latitude).reduce(0, +) / n,
            longitude: points.map(\.longitude).reduce(0, +) / n
        )
    }

    /// 사진 위치 → 블록 좌표. 위치 없는 사진은 건너뛴다
    static func photoPoint(_ photos: [PhotoRef], nearMinutes minutes: Int?) -> GeoPoint? {
        let located = photos.filter { $0.point != nil }
        guard let center = centroid(located.compactMap(\.point)) else { return nil }
        let spread = located.compactMap(\.point).map { $0.distance(to: center) }.max() ?? 0
        guard spread > clusterRadius, let minutes else { return center }
        return located.min { abs($0.takenAt.minutesOfDay - minutes) < abs($1.takenAt.minutesOfDay - minutes) }?.point
    }

    /// 자동으로 찾을 때 기준점에서 이보다 먼 결과는 버린다 (다른 나라의 같은 이름)
    static let autoMaxDistance: Double = 1_000_000

    /// 이름만으로는 찾을 수 없는 내 장소. 자동 검색하지 않는다
    static let personalNames: Set<String> = ["집", "우리집", "본가", "회사", "사무실", "학교", "학원", "친구집", "자취방", "기숙사"]

    static func isPersonal(_ name: String) -> Bool {
        personalNames.contains(normalize(name))
    }

    /// 검색 결과 → 후보 최대 limit개. 이름이 맞는 것 → 기준점에서 가까운 것 → 지도 검색 순서
    /// maxDistance: 기준점에서 이보다 먼 결과는 아예 뺀다
    static func choose(_ results: [PlaceCandidate], name: String, near bias: GeoPoint?, maxDistance: Double? = nil, limit: Int = 3) -> [PlaceCandidate] {
        // 같은 곳(30m 안)은 하나만
        var unique: [PlaceCandidate] = []
        for result in results where !unique.contains(where: { $0.id == result.id || $0.point.distance(to: result.point) < 30 }) {
            unique.append(result)
        }
        if let bias, let maxDistance {
            unique = unique.filter { $0.point.distance(to: bias) <= maxDistance }
        }
        var pool = unique
        if let bias {
            let near = unique.filter { $0.point.distance(to: bias) <= maxBiasDistance }
            if !near.isEmpty { pool = near }
        }
        let ranked = pool.enumerated().sorted { a, b in
            let sa = nameScore(a.element.name, name), sb = nameScore(b.element.name, name)
            if sa != sb { return sa > sb }
            if let bias {
                let da = a.element.point.distance(to: bias), db = b.element.point.distance(to: bias)
                if abs(da - db) > 1 { return da < db }
            }
            return a.offset < b.offset
        }
        return Array(ranked.map(\.element).prefix(limit))
    }

    /// 2: 이름이 같음, 1: 한쪽이 다른 쪽을 포함, 0: 그 외 (띄어쓰기 · 대소문자 무시)
    static func nameScore(_ candidate: String, _ name: String) -> Int {
        let a = normalize(candidate), b = normalize(name)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 2 }
        return a.contains(b) || b.contains(a) ? 1 : 0
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace }
    }

    /// "350m" · "1.2km" · "35km"
    static func distanceText(_ meters: Double) -> String {
        if meters < 1_000 { return "\(Int((meters / 10).rounded()) * 10)m" }
        if meters < 10_000 { return String(format: "%.1fkm", meters / 1_000) }
        return "\(Int((meters / 1_000).rounded()))km"
    }
}

// MARK: - 지도 검색

protocol PlaceSearching {
    /// 못 찾으면 빈 배열. 오프라인 · 제한 등은 throw (다음에 다시 한다)
    func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate]
}

struct MapKitPlaceSearch: PlaceSearching {
    /// 기준점 둘레 검색 범위 (미터)
    static let regionSpan: Double = 30_000

    func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = name
        request.resultTypes = [.pointOfInterest, .address]
        if let bias {
            request.region = MKCoordinateRegion(center: bias.coordinate, latitudinalMeters: Self.regionSpan, longitudinalMeters: Self.regionSpan)
        }
        do {
            let response = try await MKLocalSearch(request: request).start()
            return response.mapItems.map { item in
                PlaceCandidate(
                    name: item.name ?? name,
                    address: item.address?.shortAddress ?? item.address?.fullAddress,
                    latitude: item.location.coordinate.latitude,
                    longitude: item.location.coordinate.longitude,
                    mapItemId: item.identifier?.rawValue
                )
            }
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
    }
}

// MARK: - 채우기

@MainActor
final class PlaceLocator {
    static let shared = PlaceLocator()

    /// 한 번(pass)에 하는 최대 검색 수. 나머지는 다음에
    static let maxSearchesPerPass = 8

    private let searcher: PlaceSearching
    private let network: NetworkMonitor
    private let delay: Duration
    /// 마지막으로 줄 세운 일. 다음 일은 이게 끝난 뒤 시작한다 (검색이 겹치지 않게)
    private var tail: Task<Void, Never>?

    init(searcher: PlaceSearching = PreferredPlaceSearch(), network: NetworkMonitor = .shared, delay: Duration = .milliseconds(600)) {
        self.searcher = searcher
        self.network = network
        self.delay = delay
    }

    /// 지도를 볼 때: 할 일이 있는 날만 뒤에서 채운다 (화면을 막지 않는다)
    func enqueue(_ entries: [DayEntry]) {
        let targets = entries.filter(Self.hasWork)
        guard !targets.isEmpty else { return }
        Task { await fill(targets) }
    }

    /// 정리 직후 · 테스트: 앞선 일이 끝나길 기다렸다가 채운다. dayPhotos는 블록에 안 붙은 그날 사진(검색 기준점용)
    func fill(_ entries: [DayEntry], dayPhotos: [PhotoRef] = []) async {
        let previous = tail
        let task = Task {
            await previous?.value
            await pass(entries, dayPhotos: dayPhotos)
        }
        tail = task
        await task.value
    }

    static func hasWork(_ entry: DayEntry) -> Bool {
        entry.blocks.contains { block in
            guard let place = block.place else { return false }
            return place.needsLookup || (place.needsConfirmation && PlaceGeo.photoPoint(block.photos, nearMinutes: nil) != nil)
        }
    }

    private func pass(_ entries: [DayEntry], dayPhotos: [PhotoRef]) async {
        // ① 블록 사진 위치부터 모든 날에 (네트워크 없이 바로). 다음 검색의 기준점이 된다
        for entry in entries {
            for block in entry.orderedBlocks {
                guard !block.isDeleted, var place = block.place, !place.isOffMap,
                      !place.confirmed || !place.hasCoordinate,
                      let point = PlaceGeo.photoPoint(block.photos, nearMinutes: block.approxMinutes) else { continue }
                place.confirm(latitude: point.latitude, longitude: point.longitude, mapItemId: nil, address: nil, fromPhotos: true)
                block.setPlace(place, sameNameToo: false)
            }
        }

        // ② 다른 날에 확인한 같은 이름 장소 → 후보로 (집 · 회사처럼 자주 나오는 곳)
        let known = knownPlaces(in: entries.first?.modelContext)

        // ③ 이름 검색
        var searches = 0
        for entry in entries {
            for block in entry.orderedBlocks {
                guard !block.isDeleted, var place = block.place, place.needsLookup else { continue }

                // 같은 날 같은 이름을 이미 찾았으면 그대로 쓴다
                if let known = entry.blocks.first(where: { $0 !== block && $0.place?.name == place.name && $0.place?.hasCoordinate == true })?.place {
                    block.setPlace(known, sameNameToo: false)
                    continue
                }
                if let point = known[place.name] {
                    place.latitude = point.latitude
                    place.longitude = point.longitude
                    place.confirmed = false
                    place.searched = true
                    block.setPlace(place, sameNameToo: false)
                    continue
                }
                // 집 · 회사 같은 이름은 지도 검색으로 찾을 수 없다 → 사용자가 확인 시트에서 고른다
                if PlaceGeo.isPersonal(place.name) {
                    place.searched = true
                    block.setPlace(place, sameNameToo: false)
                    continue
                }

                // 오프라인 · 이번 몫을 다 썼으면 다음에
                guard network.isOnline, searches < Self.maxSearchesPerPass else { return }
                if searches > 0 { try? await Task.sleep(for: delay) }
                searches += 1
                let bias = Self.bias(for: block, in: entry, dayPhotos: dayPhotos)
                let results: [PlaceCandidate]
                do {
                    results = try await searcher.search(place.name, near: bias)
                } catch {
                    return
                }
                // 기다리는 동안 지워졌거나 바뀌었으면 건너뛴다
                guard !block.isDeleted, let current = block.place, current.name == place.name, current.needsLookup else { continue }
                place = current
                place.searched = true
                if let best = PlaceGeo.choose(results, name: place.name, near: bias, maxDistance: PlaceGeo.autoMaxDistance).first {
                    place.latitude = best.latitude
                    place.longitude = best.longitude
                    place.mapItemId = best.mapItemId
                    place.address = best.address
                    place.confirmed = false
                }
                block.setPlace(place, sameNameToo: false)
            }
        }
    }

    /// 사용자가 확인했거나 사진으로 정한 장소: 이름 → 가장 최근 좌표
    private func knownPlaces(in context: ModelContext?) -> [String: GeoPoint] {
        guard let context else { return [:] }
        let days = (try? context.fetch(FetchDescriptor<DayEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        var result: [String: GeoPoint] = [:]
        for day in days {
            for place in day.places where place.confirmed && !place.isOffMap {
                if let point = place.point { result[place.name] = point }
            }
        }
        return result
    }

    /// 검색 기준점: 앞뒤 블록 좌표(확인된 것 먼저) → 이 블록 사진 → 그날 사진 → 가까운 날 → 없음
    static func bias(for block: Block, in entry: DayEntry, dayPhotos: [PhotoRef] = []) -> GeoPoint? {
        let blocks = entry.orderedBlocks
        if let index = blocks.firstIndex(where: { $0 === block }) {
            // 가까운 이웃부터: 앞, 뒤, 앞앞, 뒤뒤…
            let neighbors = (1..<max(blocks.count, 1)).flatMap { offset in
                [index - offset, index + offset].filter { blocks.indices.contains($0) }.map { blocks[$0] }
            }
            let places = neighbors.compactMap(\.place).filter { !$0.isOffMap && $0.name != block.place?.name }
            if let point = places.first(where: { $0.confirmed && $0.hasCoordinate })?.point ?? places.first(where: \.hasCoordinate)?.point {
                return point
            }
        }
        if let point = PlaceGeo.photoPoint(block.photos, nearMinutes: block.approxMinutes) { return point }
        if let point = PlaceGeo.photoPoint(entry.photos + dayPhotos, nearMinutes: block.approxMinutes) { return point }
        return nearbyDayPoint(for: entry)
    }

    /// 그날 단서가 없으면 가까운 날(앞뒤 7일)의 확인된 장소 근처로 찾는다 (엉뚱한 나라 결과를 막는다)
    static func nearbyDayPoint(for entry: DayEntry, days: Int = 7) -> GeoPoint? {
        guard let context = entry.modelContext else { return nil }
        let start = entry.date.adding(days: -days), end = entry.date.adding(days: days)
        let nearby = (try? context.fetch(FetchDescriptor<DayEntry>(predicate: #Predicate { $0.date >= start && $0.date <= end }))) ?? []
        let sorted = nearby.filter { $0 !== entry }.sorted { abs($0.date.timeIntervalSince(entry.date)) < abs($1.date.timeIntervalSince(entry.date)) }
        for day in sorted {
            if let point = day.places.first(where: { $0.confirmed && $0.hasCoordinate && !$0.isOffMap })?.point { return point }
        }
        return nil
    }

    /// 확인 시트용 후보 (검색어를 바꿀 수 있다)
    func candidates(for block: Block, query: String? = nil) async throws -> (candidates: [PlaceCandidate], bias: GeoPoint?) {
        guard let entry = block.day, let name = query ?? block.place?.name else { return ([], nil) }
        let bias = Self.bias(for: block, in: entry)
        let results = try await searcher.search(name, near: bias)
        // 직접 입력한 이름이면 먼 곳도 보여 준다
        return (PlaceGeo.choose(results, name: name, near: bias, maxDistance: query == nil ? PlaceGeo.autoMaxDistance : nil), bias)
    }
}

extension Block {
    /// 장소를 바꾸고 "확인 필요" 표시를 맞춘다. sameNameToo면 그날 같은 이름 장소도 함께
    /// renamed: true면 장소 이름도 newPlace 이름으로 바꾼다 (검색 결과를 고른 경우)
    func setPlace(_ newPlace: Place, sameNameToo: Bool, renamed: Bool = false) {
        let name = place?.name
        let targets = sameNameToo ? (day?.blocks ?? [self]).filter { $0 === self || ($0.place?.name == name && name != nil) } : [self]
        for block in targets {
            var updated = newPlace
            if !renamed { updated.name = block.place?.name ?? newPlace.name }
            block.place = updated
            block.needsReview = updated.needsConfirmation
        }
        day?.touch()
    }
}

extension DayEntry {
    /// 확인 안 된 장소가 있는 블록 (같은 이름은 하나만, 시간순)
    var placesToConfirm: [Block] {
        var seen = Set<String>()
        return orderedBlocks.filter { block in
            guard let place = block.place, place.needsConfirmation else { return false }
            return seen.insert(place.name).inserted
        }
    }
}
