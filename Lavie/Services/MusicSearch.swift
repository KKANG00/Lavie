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

    private static func catalog(_ term: String) async throws -> [SongResult] {
        var request = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
        request.limit = 15
        let response = try await request.response()
        return response.songs.map { song in
            SongResult(
                id: song.id.rawValue,
                title: song.title,
                artist: song.artistName,
                artworkURL: song.artwork?.url(width: 600, height: 600),
                trackURL: song.url,
                appleMusicID: song.id.rawValue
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
