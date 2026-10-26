//
//  ShareCardTests.swift
//  LavieTests
//
//  하루 카드: 심플 · 지도 템플릿 · 요약은 그대로 · 원문 빼기. 내용은 모두 지어낸 것
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct ShareCardTests {
    private func makeDay() throws -> (ModelContext, DayEntry) {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let day = DayEntry(date: .now)
        context.insert(day)
        day.summary = "아침 산책, 저녁엔 하린과 국수."
        day.inputs = [RawInput(createdAt: .now, kind: .text, text: "원문: 하린이랑 국수 먹음", audioDuration: nil)]
        day.blocks.append(Block(slot: .morning, approxMinutes: 8 * 60, text: "동네 산책"))
        day.blocks.append(Block(slot: .dinner, approxMinutes: 19 * 60, text: "하린과 잔치국수", people: [Person(name: "하린")]))
        return (context, day)
    }

    @Test func summaryKeepsNames() throws {
        let (_, day) = try makeDay()
        let content = ShareCardContent.make(entry: day, options: ShareOptions(), artwork: nil)
        #expect(content.summary == "아침 산책, 저녁엔 하린과 국수.")
    }

    @Test func mapTemplateListsPlacesInOrder() throws {
        let (_, day) = try makeDay()
        day.blocks.first?.place = Place(name: "동네 공원", latitude: 37.55, longitude: 126.92)
        day.blocks.last?.place = Place(name: "국숫집", latitude: 37.56, longitude: 126.93)
        let content = ShareCardContent.make(entry: day, options: ShareOptions(template: .map), artwork: nil)
        #expect(content.stops.map(\.name) == ["동네 공원", "국숫집"])
        #expect(ShareCardContent.make(entry: day, options: ShareOptions(), artwork: nil).stops.isEmpty, "심플은 장소 목록이 없다")
    }

    @Test func togglesAndNoRawText() throws {
        let (_, day) = try makeDay()
        day.song = Song(title: "지어낸 노래", artist: nil, source: .user)
        var options = ShareOptions()
        options.showsSong = false
        let content = ShareCardContent.make(entry: day, options: options, artwork: nil)
        #expect(content.song == nil)
        // 원문은 어디에도 들어가지 않는다
        #expect(!(content.summary ?? "").contains("원문"))
    }
}
