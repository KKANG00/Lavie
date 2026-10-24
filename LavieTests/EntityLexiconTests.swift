//
//  EntityLexiconTests.swift
//  LavieTests
//

import SwiftData
import SwiftUI
import Testing
@testable import Lavie

@MainActor
struct EntityLexiconTests {
    @Test func loadsNamesFromPastBlocks() throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let day = DayEntry(date: .now)
        container.mainContext.insert(day)
        day.blocks = [
            Block(slot: .lunch, text: "회사 앞 분식집", foodName: "떡볶이, 순대", place: Place(name: "회사 앞 분식집"), people: [Person(name: "하늘")], source: .ai, order: 0),
            Block(slot: .night, text: "집에서 휴식", place: Place(name: "집"), source: .ai, order: 1),
        ]
        let lexicon = EntityLexicon.load(from: container.mainContext)
        let names = Set(lexicon.map(\.text))
        #expect(names == ["회사 앞 분식집", "떡볶이", "순대", "하늘"], "한 글자 '집'은 빠진다")
        #expect(lexicon.first?.text == "회사 앞 분식집", "긴 이름부터")
    }

    @Test func longerNameWinsOverlap() {
        let entities = [
            TranscriptEntity(text: "회사 앞 분식집", kind: .place),
            TranscriptEntity(text: "분식집", kind: .place),
            TranscriptEntity(text: "떡볶이", kind: .food),
        ]
        let text = AttributedString("회사 앞 분식집에서 떡볶이. 다른 분식집도 갔다")
        let found = EntityLexicon.matches(in: text, entities: entities).map { String(text[$0.0].characters) }
        #expect(found.sorted() == ["떡볶이", "분식집", "회사 앞 분식집"])
    }
}
