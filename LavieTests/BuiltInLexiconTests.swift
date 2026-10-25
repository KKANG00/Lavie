//
//  BuiltInLexiconTests.swift
//  LavieTests
//
//  기본 단어장: 처음 쓰는 사람의 글에서도 음식 · 장소 · 사람이 잡히는지 (지어낸 글)
//

import Foundation
import Testing
@testable import Lavie

struct BuiltInLexiconTests {
    private func found(_ text: String) -> [String: TranscriptEntity.Kind] {
        Dictionary(BuiltInLexicon.find(in: text).map { ($0.text, $0.kind) }, uniquingKeysWith: { a, _ in a })
    }

    @Test func findsFoodPeopleAndPlaces() {
        let f = found("아침에 지하철역까지 뛰었어. 회사 앞 카페에서 라떼 사고, 점심은 팀 사람들이랑 김치찌개. 저녁엔 엄마랑 망원 한강공원 걷고 강릉역에서 친구 만났어.")
        #expect(f["라떼"] == .food)
        #expect(f["김치찌개"] == .food)
        #expect(f["엄마"] == .person)
        #expect(f["친구"] == .person)
        #expect(f["회사"] == .place)
        #expect(f["지하철역"] == .place, "끝말 + 조사 떼기")
        #expect(f["한강공원"] == .place)
        #expect(f["강릉역"] == .place)
    }

    @Test func ignoresWordsInsideOtherWords() {
        let f = found("카페인 때문에 잠을 못 잤어. 회의가 길었어.")
        #expect(f["카페"] == nil)
        #expect(f.keys.allSatisfy { $0.count >= 2 })
    }

    @Test func pastRecordsWinAndLongerFirst() {
        let lexicon = [TranscriptEntity(text: "성수 카페", kind: .place)]
        let entities = EntityLexicon.entities(in: "성수 카페에서 라떼", lexicon: lexicon)
        #expect(entities.first?.text == "성수 카페")
        #expect(entities.contains { $0.text == "라떼" })
    }
}
