//
//  NaverPlaceSearch.swift
//  Lavie
//
//  국내 장소는 네이버 지역 검색이 Apple 검색보다 훨씬 정확하다("성수 카페", "을지로 노가리 골목" 등).
//  네이버 키는 앱에 두지 않고 Cloudflare Worker(relay/)가 붙인다. 앱은 중계 주소 · 앱 토큰만 안다.
//  설정(Lavie/Config/Relay.plist, git 제외)이 없거나 결과가 없으면 Apple 검색(MapKitPlaceSearch)으로 대신한다.
//

import Foundation

extension URLSession {
    /// 검색어(장소 이름 · 노래 제목)가 든 요청용: 디스크 캐시 · 쿠키를 남기지 않는다.
    /// 기본 세션은 GET 응답을 Library/Caches의 Cache.db에 URL째 저장해서, 기록에서 나온 장소 · 노래 이름이 기기에 따로 남는다.
    /// 캐시가 없어도 동작은 같다(검색은 매번 새로 한다)
    nonisolated static let noStore: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()
}

/// 중계 서버 설정. 예시: Config/Relay.example.plist
nonisolated enum RelayConfig {
    private static let values: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "Relay", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [:] }
        return dict
    }()

    static var baseURL: URL? {
        (values["RELAY_URL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    static var appToken: String? {
        (values["APP_TOKEN"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
}

struct NaverPlaceSearch: PlaceSearching {
    let baseURL: URL
    let appToken: String
    var session: URLSession = .noStore

    private struct Response: Decodable {
        struct Item: Decodable {
            let name: String
            let address: String?
            let category: String?
            let latitude: Double
            let longitude: Double
        }
        let places: [Item]
    }

    /// 네이버는 위치로 좁히는 옵션이 없어서 결과를 그대로 받고, 순위(가까운 곳 · 이름 일치)는 PlaceGeo가 매긴다
    func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate] {
        var components = URLComponents(url: baseURL.appending(path: "local"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "query", value: name)]
        var request = URLRequest(url: components.url!)
        request.setValue(appToken, forHTTPHeaderField: "X-Lavie-Token")
        request.timeoutInterval = 10
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Response.self, from: data).places.map { item in
            PlaceCandidate(
                name: item.name,
                address: item.address,
                latitude: item.latitude,
                longitude: item.longitude,
                mapItemId: "naver:\(item.latitude),\(item.longitude)",
                category: item.category
            )
        }
    }
}

/// 네이버 먼저, 못 찾거나 실패하면 Apple 검색 (해외 장소 · 중계 서버 문제)
struct PreferredPlaceSearch: PlaceSearching {
    var primary: PlaceSearching? = {
        guard let url = RelayConfig.baseURL, let token = RelayConfig.appToken else { return nil }
        return NaverPlaceSearch(baseURL: url, appToken: token)
    }()
    var fallback: PlaceSearching = MapKitPlaceSearch()

    func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate] {
        if let primary {
            do {
                let results = try await primary.search(name, near: bias)
                if !results.isEmpty { return results }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // 중계 서버 · 네이버 문제면 Apple 검색으로 대신한다
            }
        }
        return try await fallback.search(name, near: bias)
    }
}
