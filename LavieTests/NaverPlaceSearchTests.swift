//
//  NaverPlaceSearchTests.swift
//  LavieTests
//

import Foundation
import Testing
@testable import Lavie

struct PreferredPlaceSearchTests {
    private struct Fixed: PlaceSearching {
        var results: [PlaceCandidate] = []
        var error: Error?
        func search(_ name: String, near bias: GeoPoint?) async throws -> [PlaceCandidate] {
            if let error { throw error }
            return results
        }
    }

    private let naverCafe = PlaceCandidate(name: "성수 카페", address: "서울 성동구", latitude: 37.54, longitude: 127.05)
    private let appleCafe = PlaceCandidate(name: "Seongsu Cafe", address: nil, latitude: 37.55, longitude: 127.06)

    @Test func usesNaverWhenItFindsSomething() async throws {
        let search = PreferredPlaceSearch(primary: Fixed(results: [naverCafe]), fallback: Fixed(results: [appleCafe]))
        #expect(try await search.search("성수 카페", near: nil) == [naverCafe])
    }

    @Test func fallsBackWhenNaverIsEmpty() async throws {
        let search = PreferredPlaceSearch(primary: Fixed(results: []), fallback: Fixed(results: [appleCafe]))
        #expect(try await search.search("파리 루브르", near: nil) == [appleCafe])
    }

    @Test func fallsBackWhenRelayFails() async throws {
        let search = PreferredPlaceSearch(primary: Fixed(error: URLError(.badServerResponse)), fallback: Fixed(results: [appleCafe]))
        #expect(try await search.search("성수 카페", near: nil) == [appleCafe])
    }

    @Test func appleOnlyWithoutRelayConfig() async throws {
        let search = PreferredPlaceSearch(primary: nil, fallback: Fixed(results: [appleCafe]))
        #expect(try await search.search("성수 카페", near: nil) == [appleCafe])
    }
}
