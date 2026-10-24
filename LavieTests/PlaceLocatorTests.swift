//
//  PlaceLocatorTests.swift
//  LavieTests
//
//  장소 좌표: 사진 위치 · 후보 고르기 · 지도에서 빼기 · 예전 기록 읽기. 장소는 모두 지어낸 것
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct PlaceGeoTests {
    private let day = Date.now.startOfDay

    private func photo(_ minutes: Int, _ lat: Double?, _ lon: Double?) -> PhotoRef {
        PhotoRef(localIdentifier: UUID().uuidString, takenAt: day.addingTimeInterval(TimeInterval(minutes * 60)), latitude: lat, longitude: lon)
    }

    @Test func clusteredPhotosUseCentroid() throws {
        let photos = [photo(600, 37.5000, 127.0000), photo(610, 37.5010, 127.0010), photo(620, nil, nil)]
        let point = try #require(PlaceGeo.photoPoint(photos, nearMinutes: 900))
        #expect(abs(point.latitude - 37.5005) < 0.00001)
        #expect(abs(point.longitude - 127.0005) < 0.00001)
    }

    @Test func spreadPhotosUseNearestToBlockTime() throws {
        // 두 사진이 수 km 떨어져 있으면 블록 시각에 가까운 사진
        let photos = [photo(600, 37.50, 127.00), photo(900, 37.60, 127.10)]
        let point = try #require(PlaceGeo.photoPoint(photos, nearMinutes: 880))
        #expect(point == GeoPoint(latitude: 37.60, longitude: 127.10))
        // 블록 시각을 모르면 가운데
        let center = try #require(PlaceGeo.photoPoint(photos, nearMinutes: nil))
        #expect(abs(center.latitude - 37.55) < 0.00001)
    }

    @Test func photosWithoutLocationGiveNothing() {
        #expect(PlaceGeo.photoPoint([photo(600, nil, nil)], nearMinutes: 600) == nil)
        #expect(PlaceGeo.photoPoint([], nearMinutes: nil) == nil)
    }

    private func candidate(_ name: String, _ lat: Double, _ lon: Double) -> PlaceCandidate {
        PlaceCandidate(name: name, address: nil, latitude: lat, longitude: lon, mapItemId: name)
    }

    @Test func chooseRanksNameMatchThenDistance() {
        let bias = GeoPoint(latitude: 37.50, longitude: 127.00)
        let results = [
            candidate("달빛 서점 본점", 37.52, 127.02),   // 이름 포함, 조금 멂
            candidate("별빛 문구", 37.501, 127.001),      // 이름 다름, 가까움
            candidate("달빛서점", 37.51, 127.01),         // 띄어쓰기만 다른 같은 이름
            candidate("달빛 서점 2호점", 37.505, 127.005), // 이름 포함, 가까움
        ]
        let chosen = PlaceGeo.choose(results, name: "달빛 서점", near: bias)
        #expect(chosen.map(\.name) == ["달빛서점", "달빛 서점 2호점", "달빛 서점 본점"])
    }

    @Test func chooseDropsFarResultsWhenNearOnesExist() {
        let bias = GeoPoint(latitude: 35.10, longitude: 129.00)
        let results = [
            PlaceCandidate(name: "파도 식당", address: nil, latitude: 37.50, longitude: 127.00, mapItemId: "far"),
            PlaceCandidate(name: "파도 식당", address: nil, latitude: 35.11, longitude: 129.01, mapItemId: "near"),
        ]
        let chosen = PlaceGeo.choose(results, name: "파도 식당", near: bias)
        #expect(chosen.count == 1)
        #expect(chosen.first?.latitude == 35.11)
        // 가까운 게 하나도 없으면 먼 것도 후보로 둔다
        #expect(PlaceGeo.choose([results[0]], name: "파도 식당", near: bias).count == 1)
    }

    @Test func chooseKeepsTopThreeAndMergesDuplicates() {
        let results = (0..<5).map { candidate("구름 공원 \($0)", 37.5 + Double($0) * 0.01, 127.0) }
            + [PlaceCandidate(name: "구름 공원 0", address: nil, latitude: 37.50001, longitude: 127.0, mapItemId: "other")]
        let chosen = PlaceGeo.choose(results, name: "구름 공원", near: nil)
        #expect(chosen.count == 3)
        #expect(chosen.map(\.name) == ["구름 공원 0", "구름 공원 1", "구름 공원 2"])
    }

    @Test func distanceText() {
        #expect(PlaceGeo.distanceText(347) == "350m")
        #expect(PlaceGeo.distanceText(1_240) == "1.2km")
        #expect(PlaceGeo.distanceText(35_400) == "35km")
    }
}

@MainActor
struct PlaceFlagTests {
    @Test func removeFromMapClearsCoordinateAndStopsLookup() {
        var place = Place(name: "노을 카페", latitude: 37.5, longitude: 127.0, mapItemId: "x", confirmed: false)
        #expect(place.needsConfirmation)
        place.removeFromMap()
        #expect(place.isOffMap)
        #expect(!place.hasCoordinate)
        #expect(!place.needsConfirmation)
        #expect(!place.needsLookup)
        #expect(RouteStop.stops(for: [place]).isEmpty)
    }

    @Test func confirmClearsNoMapLink() {
        var place = Place(name: "노을 카페", confirmed: false)
        place.removeFromMap()
        place.confirm(latitude: 37.5, longitude: 127.0, mapItemId: nil, address: "어딘가 1", fromPhotos: false)
        #expect(!place.isOffMap)
        #expect(place.confirmed)
        #expect(RouteStop.stops(for: [place]).count == 1)
    }

    @Test func needsLookupOnlyWhenNoCoordinateAndNotSearched() {
        var place = Place(name: "숲속 도서관", confirmed: false)
        #expect(place.needsLookup)
        place.searched = true
        #expect(!place.needsLookup)
        #expect(place.needsConfirmation)
    }

    @Test func unconfirmedStopIsTentative() {
        let stops = RouteStop.stops(for: [
            Place(name: "가", latitude: 37.5, longitude: 127.0),
            Place(name: "나", latitude: 37.6, longitude: 127.1, confirmed: false),
        ])
        #expect(stops.map(\.confirmed) == [true, false])
    }

    @Test func decodesOldPlaceWithoutNewKeys() throws {
        let old = #"{"name":"옛 골목","latitude":37.5,"longitude":127.0,"confirmed":false}"#
        let place = try JSONDecoder().decode(Place.self, from: Data(old.utf8))
        #expect(place.name == "옛 골목")
        #expect(place.noMapLink == nil)
        #expect(place.searched == nil)
        #expect(place.fromPhotos == nil)
        #expect(place.address == nil)
        #expect(!place.isOffMap)
        #expect(place.needsConfirmation)
    }

    @Test func roundTripsNewKeys() throws {
        var place = Place(name: "새 골목")
        place.removeFromMap()
        let decoded = try JSONDecoder().decode(Place.self, from: JSONEncoder().encode(place))
        #expect(decoded == place)
        #expect(decoded.noMapLink == true)
    }
}

/// 가짜 지도 검색: 이름별 결과, 호출 기록
private final class StubSearch: PlaceSearching {
    var results: [String: [PlaceCandidate]] = [:]
    var error: Error?
    var calls: [(name: String, bias: GeoPoint?)] = []

    func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate] {
        calls.append((name, bias))
        if let error { throw error }
        return results[name] ?? []
    }
}

@MainActor
struct PlaceLocatorTests {
    let container: ModelContainer
    let entry: DayEntry
    let day = Date.now.startOfDay

    init() throws {
        container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        entry = DayEntry(date: day)
        container.mainContext.insert(entry)
    }

    private func network(online: Bool) -> NetworkMonitor {
        let monitor = NetworkMonitor(monitoring: false)
        monitor.isOnline = online
        return monitor
    }

    private func add(_ text: String, place: Place?, minutes: Int, photos: [PhotoRef] = []) -> Block {
        let block = Block(slot: Slot.from(minutes: minutes), approxMinutes: minutes, text: text, place: place, photos: photos, source: .ai, needsReview: place?.confirmed == false, order: entry.blocks.count)
        entry.blocks.append(block)
        return block
    }

    @Test func photoLocationConfirmsWithoutSearching() async {
        let search = StubSearch()
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        let photo = PhotoRef(localIdentifier: "p1", takenAt: day.addingTimeInterval(600 * 60), latitude: 37.55, longitude: 126.95)
        let block = add("빵 사러 감", place: Place(name: "보리 베이커리", confirmed: false), minutes: 600, photos: [photo])

        await locator.fill([entry])

        #expect(search.calls.isEmpty)
        #expect(block.place?.confirmed == true)
        #expect(block.place?.fromPhotos == true)
        #expect(block.place?.latitude == 37.55)
        #expect(block.needsReview == false)
    }

    @Test func nameSearchStoresBestCandidateUnconfirmed() async {
        let search = StubSearch()
        search.results["보리 베이커리"] = [PlaceCandidate(name: "보리 베이커리", address: "가상로 1", latitude: 37.551, longitude: 126.951, mapItemId: "m1")]
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        _ = add("산책", place: Place(name: "호수 공원", latitude: 37.55, longitude: 126.95), minutes: 540)
        let block = add("빵 사러 감", place: Place(name: "보리 베이커리", confirmed: false), minutes: 600)

        await locator.fill([entry])

        // 앞 블록 좌표 근처로 찾는다
        #expect(search.calls.first?.bias == GeoPoint(latitude: 37.55, longitude: 126.95))
        #expect(block.place?.latitude == 37.551)
        #expect(block.place?.confirmed == false)
        #expect(block.place?.mapItemId == "m1")
        #expect(block.needsReview)
        #expect(entry.placesToConfirm.map(\.text) == ["빵 사러 감"])
    }

    @Test func notFoundIsNotSearchedAgain() async {
        let search = StubSearch()
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        let block = add("모임", place: Place(name: "지어낸 아지트", confirmed: false), minutes: 1200)

        await locator.fill([entry])
        await locator.fill([entry])

        #expect(search.calls.count == 1)
        #expect(block.place?.searched == true)
        #expect(block.place?.hasCoordinate == false)
        #expect(!PlaceLocator.hasWork(entry))
    }

    @Test func offMapPlacesAreSkipped() async {
        let search = StubSearch()
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        var place = Place(name: "비밀 장소", confirmed: false)
        place.removeFromMap()
        let photo = PhotoRef(localIdentifier: "p2", takenAt: day, latitude: 37.5, longitude: 127.0)
        let block = add("쉼", place: place, minutes: 800, photos: [photo])

        await locator.fill([entry])

        #expect(search.calls.isEmpty)
        #expect(block.place?.hasCoordinate == false)
        #expect(block.place?.isOffMap == true)
    }

    @Test func offlineSkipsQuietlyAndRetriesLater() async {
        let search = StubSearch()
        let offline = network(online: false)
        let locator = PlaceLocator(searcher: search, network: offline, delay: .zero)
        let block = add("점심", place: Place(name: "국수 가게", confirmed: false), minutes: 740)

        await locator.fill([entry])
        #expect(search.calls.isEmpty)
        #expect(block.place?.searched == nil)

        // 검색이 실패(연결 끊김)해도 찾아본 것으로 치지 않는다
        offline.isOnline = true
        search.error = URLError(.notConnectedToInternet)
        await locator.fill([entry])
        #expect(search.calls.count == 1)
        #expect(block.place?.searched == nil)
        #expect(PlaceLocator.hasWork(entry))
    }

    @Test func searchesAreCappedPerPass() async {
        let search = StubSearch()
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        for i in 0..<(PlaceLocator.maxSearchesPerPass + 3) {
            _ = add("일 \(i)", place: Place(name: "가상 장소 \(i)", confirmed: false), minutes: 600 + i)
        }

        await locator.fill([entry])
        #expect(search.calls.count == PlaceLocator.maxSearchesPerPass)
        await locator.fill([entry])
        #expect(search.calls.count == PlaceLocator.maxSearchesPerPass + 3)
    }

    @Test func sameNameIsSearchedOnceAndConfirmedTogether() async {
        let search = StubSearch()
        search.results["작은 집"] = [PlaceCandidate(name: "작은 집", address: nil, latitude: 37.4, longitude: 127.1, mapItemId: nil)]
        let locator = PlaceLocator(searcher: search, network: network(online: true), delay: .zero)
        let morning = add("아침", place: Place(name: "작은 집", confirmed: false), minutes: 480)
        let night = add("잠", place: Place(name: "작은 집", confirmed: false), minutes: 1380)

        await locator.fill([entry])
        #expect(search.calls.count == 1)
        #expect(night.place?.latitude == 37.4)
        #expect(entry.placesToConfirm.count == 1)

        // 확인 시트에서 고르면 같은 이름 장소도 함께 확정된다
        var place = morning.place!
        place.confirm(latitude: 37.41, longitude: 127.11, mapItemId: nil, address: nil)
        morning.setPlace(place, sameNameToo: true)
        #expect(night.place?.confirmed == true)
        #expect(night.place?.latitude == 37.41)
        #expect(night.needsReview == false)
        #expect(entry.placesToConfirm.isEmpty)
    }
}

@MainActor
struct PlaceBiasTests {
    @Test func fallsBackToNearbyDayWhenDayHasNoClue() throws {
        let container = try ModelContainer(for: DayEntry.self, Block.self, Trip.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let today = Date.now.startOfDay
        let other = DayEntry(date: today.adding(days: -2))
        container.mainContext.insert(other)
        other.blocks.append(Block(slot: .morning, text: "산책", place: Place(name: "언덕 공원", latitude: 35.1, longitude: 129.0)))
        let far = DayEntry(date: today.adding(days: -30))
        container.mainContext.insert(far)
        far.blocks.append(Block(slot: .morning, text: "여행", place: Place(name: "먼 곳", latitude: 33.0, longitude: 126.0)))
        let entry = DayEntry(date: today)
        container.mainContext.insert(entry)
        let block = Block(slot: .lunch, text: "점심", place: Place(name: "작은 식당", confirmed: false))
        entry.blocks.append(block)

        #expect(PlaceLocator.bias(for: block, in: entry) == GeoPoint(latitude: 35.1, longitude: 129.0))
    }
}

@MainActor
struct PlaceAutoRulesTests {
    @Test func farResultsAreDroppedForAutoSearch() {
        let bias = GeoPoint(latitude: 37.5, longitude: 127.0)
        let abroad = PlaceCandidate(name: "구름", address: nil, latitude: 34.1, longitude: -118.3, mapItemId: "a")
        #expect(PlaceGeo.choose([abroad], name: "구름", near: bias, maxDistance: PlaceGeo.autoMaxDistance).isEmpty)
        #expect(PlaceGeo.choose([abroad], name: "구름", near: bias).count == 1)
    }

    @Test func personalNamesAreNotSearched() async throws {
        let container = try ModelContainer(for: DayEntry.self, Block.self, Trip.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let entry = DayEntry(date: Date.now.startOfDay)
        container.mainContext.insert(entry)
        let block = Block(slot: .night, text: "쉼", place: Place(name: "우리 집", confirmed: false))
        entry.blocks.append(block)
        let search = StubSearch()
        let net = NetworkMonitor(monitoring: false)
        let locator = PlaceLocator(searcher: search, network: net, delay: .zero)

        await locator.fill([entry])

        #expect(search.calls.isEmpty)
        #expect(block.place?.searched == true)
        #expect(block.place?.needsConfirmation == true)
    }

    @Test func reusesConfirmedPlaceFromAnotherDayAsCandidate() async throws {
        let container = try ModelContainer(for: DayEntry.self, Block.self, Trip.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let today = Date.now.startOfDay
        let before = DayEntry(date: today.adding(days: -40))
        container.mainContext.insert(before)
        before.blocks.append(Block(slot: .morning, text: "출근", place: Place(name: "회사", latitude: 37.4, longitude: 127.1)))
        let entry = DayEntry(date: today)
        container.mainContext.insert(entry)
        let block = Block(slot: .afternoon, text: "회의", place: Place(name: "회사", confirmed: false))
        entry.blocks.append(block)
        let search = StubSearch()
        let locator = PlaceLocator(searcher: search, network: NetworkMonitor(monitoring: false), delay: .zero)

        await locator.fill([entry])

        #expect(search.calls.isEmpty)
        #expect(block.place?.latitude == 37.4)
        #expect(block.place?.confirmed == false)
    }
}
