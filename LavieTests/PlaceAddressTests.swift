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
}
