//
//  ShareCardTests.swift
//  LavieTests
//
//  공유 카드: 사람 이름 가리기 · 원문 빼기. 이름 · 내용은 모두 지어낸 것
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct ShareCardTests {
    @Test func masksKnownNames() {
        let text = ShareCardContent.mask("저녁엔 하린·도윤과 칼국수. 하린이 계산했다.", names: ["하린", "도윤"])
        #expect(text == "저녁엔 ○○·○○과 칼국수. ○○이 계산했다.")
    }

    @Test func longerNameFirst() {
        // "하린"이 먼저 바뀌면 "○○아"가 남는다
        let text = ShareCardContent.mask("하린아랑 하린 만남", names: ["하린", "하린아"])
        #expect(text == "○○랑 ○○ 만남")
    }

    @Test func emptyNamesLeaveText() {
        #expect(ShareCardContent.mask("공원 산책", names: []) == "공원 산책")
        #expect(ShareCardContent.mask("공원 산책", names: ["", "  "]) == "공원 산책")
    }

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

    @Test func namesOffMasksSummaryAndBlocks() throws {
        let (_, day) = try makeDay()
        let content = ShareCardContent.make(entry: day, options: ShareOptions(template: .c), artwork: nil)
        #expect(content.summary == "아침 산책, 저녁엔 ○○과 국수.")
        #expect(content.slots.first { $0.slot == .dinner }?.text == "○○과 잔치국수")
        #expect(content.people.isEmpty, "이름을 끄면 사람 칩도 없다")
    }

    @Test func namesOnKeepsText() throws {
        let (_, day) = try makeDay()
        var options = ShareOptions(template: .c)
        options.showsNames = true
        let content = ShareCardContent.make(entry: day, options: options, artwork: nil)
        #expect(content.summary == "아침 산책, 저녁엔 하린과 국수.")
        #expect(content.people == ["하린"])
    }

    @Test func togglesAndTemplateA() throws {
        let (_, day) = try makeDay()
        day.song = Song(title: "지어낸 노래", artist: nil, source: .user)
        var options = ShareOptions(template: .a)
        options.showsSong = false
        let content = ShareCardContent.make(entry: day, options: options, artwork: nil)
        #expect(content.song == nil)
        #expect(content.slots.isEmpty, "A에는 시간대가 없다")
        // 원문은 어디에도 들어가지 않는다
        let rendered = [content.summary ?? ""] + content.slots.compactMap(\.text)
        #expect(!rendered.contains { $0.contains("원문") })
    }
}
