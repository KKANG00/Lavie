//
//  MusicSearch.swift
//  Lavie
//
//  오늘의 음악 실시간 검색. Apple Music 카탈로그(MusicKit)를 우선 쓴다:
//  사용자 나라 스토어라 한국 노래가 한국어 제목으로 나온다. 구독 · 비용 없음.
//  Apple Music 접근을 거절했거나 쓸 수 없으면 iTunes 검색으로 대신한다(제목이 영어일 수 있음).
//

import Foundation
import MusicKit

nonisolated struct SongResult: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let artist: String
    let artworkURL: URL?
    let trackURL: URL?
    /// Apple Music 카탈로그 ID (iTunes 검색 결과면 nil)
    let appleMusicID: String?
}

enum MusicSearch {
    static func search(_ term: String) async throws -> [SongResult] {
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        if await canUseAppleMusic() {
            do {
                return try await catalog(term)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // 카탈로그 요청이 안 되면(토큰 · 네트워크 문제 등) iTunes로 대신한다
            }
        }
        return try await itunes(term)
    }

    /// 처음이면 Apple Music 접근을 묻는다
    private static func canUseAppleMusic() async -> Bool {
        switch MusicAuthorization.currentStatus {
        case .authorized: true
        case .notDetermined: await MusicAuthorization.request() == .authorized
        default: false
        }
    }

    private struct CatalogResponse: Decodable {
        struct Results: Decodable {
            struct Songs: Decodable { let data: [Item] }
            let songs: Songs?
        }
        struct Item: Decodable {
            struct Attributes: Decodable {
                struct Artwork: Decodable { let url: String }
                let name: String
                let artistName: String
                let artwork: Artwork?
                let url: URL?
            }
            let id: String
            let attributes: Attributes
        }
        let results: Results
    }

    /// 카탈로그 검색. MusicCatalogSearchRequest는 언어를 고를 수 없어 한국 스토어에서도 영어 제목이 와서
    /// (실측 2026-10-24 "밤편지" → "Through the Night") API를 직접 불러 한국어(l=ko-KR)로 받는다. 토큰은 MusicKit이 붙인다
    private static func catalog(_ term: String) async throws -> [SongResult] {
        let storefront = (try? await MusicDataRequest.currentCountryCode) ?? "kr"
        var components = URLComponents(string: "https://api.music.apple.com/v1/catalog/\(storefront)/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "types", value: "songs"),
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "l", value: "ko-KR"),
        ]
        let response = try await MusicDataRequest(urlRequest: URLRequest(url: components.url!)).response()
        let items = try JSONDecoder().decode(CatalogResponse.self, from: response.data).results.songs?.data ?? []
        return items.map { item in
            let artwork = item.attributes.artwork.map {
                $0.url.replacingOccurrences(of: "{w}", with: "600").replacingOccurrences(of: "{h}", with: "600")
            }
            return SongResult(
                id: item.id,
                title: item.attributes.name,
                artist: item.attributes.artistName,
                artworkURL: artwork.flatMap(URL.init(string:)),
                trackURL: item.attributes.url,
                appleMusicID: item.id
            )
        }
    }

    private struct ITunesResponse: Decodable {
        struct Item: Decodable {
            let trackId: Int
            let trackName: String?
            let artistName: String?
            let artworkUrl100: String?
            let trackViewUrl: String?
        }
        let results: [Item]
    }

    /// 한국 스토어(country=KR)는 결과가 비어서 기본 스토어로 검색한다 (MusicArtwork와 같음)
    private static func itunes(_ term: String) async throws -> [SongResult] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "15"),
        ]
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        return try JSONDecoder().decode(ITunesResponse.self, from: data).results.compactMap { item in
            guard let title = item.trackName else { return nil }
            return SongResult(
                id: String(item.trackId),
                title: title,
                artist: item.artistName ?? "",
                artworkURL: item.artworkUrl100.flatMap { URL(string: $0.replacingOccurrences(of: "100x100bb", with: "600x600bb")) },
                trackURL: item.trackViewUrl.flatMap(URL.init(string:)),
                appleMusicID: nil
            )
        }
    }
}
