//
//  PlaceAddressTests.swift
//  LavieTests
//

import Foundation
import Testing
@testable import Lavie

struct PlaceAddressTests {
    @Test(arguments: [
        ("서울특별시 성동구 성수동2가 289-5", "성수동"),
        ("서울특별시 마포구 연남동 223-14", "연남동"),
        ("제주특별자치도 서귀포시 성산읍 고성리 1", "성산읍"),
        ("부산광역시 해운대구", "해운대구"),
    ])
    func neighborhood(_ address: String, _ expected: String) {
        #expect(PlaceAddress.neighborhood(in: address) == expected)
    }

    @Test func queryAddsNeighborhoodOnce() {
        #expect(PlaceAddress.query("카페", near: "성수동") == "성수동 카페")
        #expect(PlaceAddress.query("성수동 카페", near: "성수동") == "성수동 카페")
        #expect(PlaceAddress.query("카페", near: nil) == "카페")
    }

    @Test func clustersNearbyPhotos() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func photo(_ minutes: Double, _ lat: Double, _ lon: Double) -> PhotoRef {
            PhotoRef(localIdentifier: UUID().uuidString, takenAt: base.addingTimeInterval(minutes * 60), latitude: lat, longitude: lon)
        }
        let photos = [
            photo(0, 37.5440, 127.0560), photo(10, 37.5441, 127.0561),   // 같은 곳
            photo(120, 37.5600, 126.9250),                              // 다른 동네
            PhotoRef(localIdentifier: "no-gps", takenAt: base, latitude: nil, longitude: nil),
        ]
        let clusters = PlaceAddress.clusters(photos)
        #expect(clusters.count == 2)
        #expect(clusters[0].count == 2)
        #expect(clusters[0].last > clusters[0].first)
    }
}
