//
//  TripHintTests.swift
//  LavieTests
//
//  여행 같은 날: 여행 단어 · 평소 위치에서 100km 넘게 · 평소 위치를 모를 때
//

import CoreLocation
import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct TripHintTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    private func day(_ offset: Int, text: String, at coordinate: (Double, Double)?, in context: ModelContext) -> DayEntry {
        let entry = DayEntry(date: Date.now.startOfDay.adding(days: -offset))
        context.insert(entry)
        let block = Block(slot: .afternoon, text: text)
        if let coordinate {
            block.place = Place(name: "어딘가", latitude: coordinate.0, longitude: coordinate.1)
        }
        context.insert(block)
        block.day = entry
        return entry
    }

    @Test func travelWordsAreEnough() throws {
        let context = try makeContext()
        let entry = day(1, text: "KTX 타고 숙소 도착", at: nil, in: context)
        #expect(TripHint.looksLikeTrip(entry, others: []))
        #expect(!TripHint.mentionsTravel("공원 산책하고 국수 먹음"))
    }

    @Test func farFromUsualPlaceLooksLikeTrip() throws {
        let context = try makeContext()
        // 평소: 서울 시내 한 동네 (지어낸 좌표)
        let usual = (1...6).map { day($0 + 10, text: "동네 산책", at: (37.55 + Double($0) * 0.001, 126.92), in: context) }
        let near = day(1, text: "카페에서 책 읽기", at: (37.57, 126.98), in: context)
        let far = day(2, text: "바다 보며 커피", at: (37.77, 128.95), in: context)
        let all = usual + [near, far]
        #expect(!TripHint.looksLikeTrip(near, others: all))
        #expect(TripHint.looksLikeTrip(far, others: all))
    }

    @Test func unknownHomeNeedsWords() throws {
        let context = try makeContext()
        let far = day(1, text: "바다 보며 커피", at: (37.77, 128.95), in: context)
        let other = day(2, text: "동네 산책", at: (37.55, 126.92), in: context)
        #expect(!TripHint.looksLikeTrip(far, others: [far, other]), "위치가 5개 미만이면 거리로는 판단하지 않는다")
    }
}

@MainActor
struct TripCandidatesTests {
    @Test func sampleCandidateSpansThreeDays() throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        SampleData.seed(into: context)
        SampleData.seedSampleTrip(into: context, asCandidate: true)
        let entries = try context.fetch(FetchDescriptor<DayEntry>())
        let trips = try context.fetch(FetchDescriptor<Trip>())
        let defaults = try #require(UserDefaults(suiteName: "TripCandidatesTests"))
        defaults.removePersistentDomain(forName: "TripCandidatesTests")
        let candidates = TripCandidates.find(entries: entries, trips: trips, defaults: defaults)
        let first = try #require(candidates.first)
        #expect(first.dayCount == 3, "\(candidates.map { $0.days.map { "\($0.date) \($0.reasons)" } })")
        #expect(first.suggestedTitle.hasPrefix("강릉"))
    }
}
