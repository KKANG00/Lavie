//
//  MusicArtwork.swift
//  Lavie
//
//  iTunes 검색 API로 앨범아트를 찾는다. 키 · 멤버십 불필요.
//  - 한국 스토어(country=KR)는 결과가 비어서 기본 스토어로 검색한다(실측 2026-10-16)
//  - 결과 제목은 영어일 수 있어("밤편지" → "Through the Night") 제목은 사용자 것을 그대로 두고 아트만 쓴다
//  TODO: 출시 전 Apple 이용 조건(앨범아트 표시 · 링크 표기) 확인
//

import Foundation

nonisolated enum MusicArtwork {
    struct Match: Sendable {
        let artworkURL: URL
        let trackURL: URL?
    }

    private struct Response: Decodable {
        struct Item: Decodable {
            let artworkUrl100: String?
            let trackViewUrl: String?
        }
        let results: [Item]
    }

    static func search(title: String, artist: String?) async throws -> Match? {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: [artist, title].compactMap { $0 }.joined(separator: " ")),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        let (data, _) = try await URLSession.noStore.data(from: components.url!)
        guard let item = try JSONDecoder().decode(Response.self, from: data).results.first,
              let small = item.artworkUrl100,
              let url = URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
        else { return nil }
        return Match(artworkURL: url, trackURL: item.trackViewUrl.flatMap(URL.init(string:)))
    }
}
