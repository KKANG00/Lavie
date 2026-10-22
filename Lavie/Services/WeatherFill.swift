//
//  WeatherFill.swift
//  Lavie
//
//  날씨 자동 채우기 (PRD §4.6): 말 속 언급 · 직접 고른 날씨가 없을 때만 WeatherKit으로 채운다.
//  위치는 ① 그날 좌표가 확인된 장소 ② 그날 사진 위치 ③ (오늘 · 최근이면) 현재 위치 순서로 고른다.
//

import CoreLocation
import MapKit
import WeatherKit

@MainActor
enum WeatherFill {
    /// 이번 실행에서 이미 시도한 날 (실패해도 계속 다시 부르지 않게)
    private static var attempted: Set<Date> = []

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "weatherAutoFill") as? Bool ?? true
    }

    static func fillIfNeeded(_ entry: DayEntry) async {
        // 오프라인이면 시도한 것으로 치지 않는다 (연결되면 다시 채운다)
        guard isEnabled, entry.weather == nil, !entry.blocks.isEmpty, NetworkMonitor.shared.isOnline,
              entry.date <= Date.now, !attempted.contains(entry.date) else { return }
        attempted.insert(entry.date)
        guard let location = await location(for: entry) else { return }
        guard let weather = try? await fetch(date: entry.date, location: location) else { return }
        // 기다리는 동안 사용자가 고른 날씨가 생겼으면 덮어쓰지 않는다
        guard entry.weather == nil else { return }
        entry.weather = weather
        entry.touch()
    }

    /// 그날 대표 위치
    static func location(for entry: DayEntry) async -> CLLocation? {
        if let place = entry.places.first(where: { $0.hasCoordinate && $0.confirmed }) {
            return CLLocation(latitude: place.latitude!, longitude: place.longitude!)
        }
        if let photo = entry.photos.first(where: { $0.latitude != nil && $0.longitude != nil }) {
            return CLLocation(latitude: photo.latitude!, longitude: photo.longitude!)
        }
        // 사진 보관함의 그날 사진 위치 (블록에 안 붙은 사진 포함)
        if let photo = PhotoLibrary.dayPhotos(for: entry.date).first(where: { $0.latitude != nil && $0.longitude != nil }) {
            return CLLocation(latitude: photo.latitude!, longitude: photo.longitude!)
        }
        // 오늘이나 최근 사흘이면 지금 위치도 그날 근처라고 본다
        if entry.date >= Date.now.startOfDay.adding(days: -3) {
            return await currentLocation()
        }
        return nil
    }

    /// 사용 중에만 위치 권한으로 한 번 받는다 (10초 안에 못 받으면 포기)
    private static func currentLocation() async -> CLLocation? {
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        return try? await withTimeout(.seconds(10)) {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location }
                if update.authorizationDenied || update.authorizationDeniedGlobally { throw CancellationError() }
            }
            throw CancellationError()
        }
    }

    static func fetch(date: Date, location: CLLocation) async throws -> Weather {
        let start = date.startOfDay
        let days = try await WeatherService.shared.weather(
            for: location,
            including: .daily(startDate: start, endDate: start.adding(days: 1))
        )
        guard let day = days.first(where: { Calendar.current.isDate($0.date, inSameDayAs: start) }) ?? days.first else {
            throw CancellationError()
        }
        return Weather(
            condition: condition(from: day.condition),
            tempHigh: day.highTemperature.converted(to: .celsius).value.rounded(),
            tempLow: day.lowTemperature.converted(to: .celsius).value.rounded(),
            source: .api,
            locationName: await cityName(for: location)
        )
    }

    private static func cityName(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = Locale(identifier: "ko_KR")
        let items = try? await request.mapItems
        guard let city = items?.first?.addressRepresentations?.cityName else { return nil }
        // "서울특별시" → "서울", "부산광역시" → "부산"
        for suffix in ["특별자치시", "특별자치도", "특별시", "광역시"] where city.hasSuffix(suffix) {
            return String(city.dropLast(suffix.count))
        }
        return city
    }

    static func condition(from condition: WeatherKit.WeatherCondition) -> Lavie.WeatherCondition {
        switch condition {
        case .clear, .mostlyClear, .hot, .frigid: .clear
        case .partlyCloudy, .breezy, .windy: .partlyCloudy
        case .mostlyCloudy, .cloudy, .blowingDust: .cloudy
        case .foggy, .haze, .smoky: .fog
        case .drizzle, .rain, .heavyRain, .sunShowers, .freezingDrizzle, .freezingRain, .hail: .rain
        case .snow, .flurries, .sunFlurries, .heavySnow, .sleet, .blizzard, .blowingSnow, .wintryMix: .snow
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .tropicalStorm, .hurricane: .thunder
        @unknown default: .cloudy
        }
    }

    /// Apple 날씨 출처 링크(WeatherKit 이용 조건)
    static func legalURL() async -> URL? {
        try? await WeatherService.shared.attribution.legalPageURL
    }
}
