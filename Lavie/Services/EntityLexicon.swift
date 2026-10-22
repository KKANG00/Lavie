//
//  EntityLexicon.swift
//  Lavie
//
//  기록 화면 하이라이트용 단어장: 지난 기록에 나온 장소 · 음식 · 사람 · 노래 이름.
//  기기 안에서 바로 찾는다(네트워크 · 모델 호출 없음). 처음 나온 이름은 정리된 뒤부터 잡힌다.
//

import SwiftData
import SwiftUI

enum EntityLexicon {
    /// 한 글자 이름("집" 등)은 너무 자주 겹쳐서 뺀다
    static let minLength = 2

    static func load(from context: ModelContext) -> [TranscriptEntity] {
        var seen = Set<String>()
        var result: [TranscriptEntity] = []
        func add(_ raw: String?, _ kind: TranscriptEntity.Kind) {
            guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  text.count >= minLength, seen.insert(text).inserted else { return }
            result.append(TranscriptEntity(text: text, kind: kind))
        }

        let blocks = (try? context.fetch(FetchDescriptor<Block>())) ?? []
        for block in blocks {
            add(block.place?.name, .place)
            for food in (block.foodName ?? "").split(whereSeparator: { ",·/".contains($0) }) {
                add(String(food), .food)
            }
            for person in block.people { add(person.name, .person) }
        }
        let days = (try? context.fetch(FetchDescriptor<DayEntry>())) ?? []
        for day in days { add(day.song?.title, .music) }

        // 긴 이름부터: "회사 앞 기사식당"이 "기사식당"보다 먼저 칠해지게
        return result.sorted { $0.text.count > $1.text.count }
    }

    /// 글에 나온 단어장 항목과 그 위치. 겹치면 먼저(긴 것) 잡힌 쪽을 쓴다
    static func matches(in text: AttributedString, entities: [TranscriptEntity]) -> [(Range<AttributedString.Index>, TranscriptEntity)] {
        var found: [(Range<AttributedString.Index>, TranscriptEntity)] = []
        for entity in entities {
            var searchRange = text.startIndex..<text.endIndex
            while let range = text[searchRange].range(of: entity.text) {
                if !found.contains(where: { $0.0.overlaps(range) }) {
                    found.append((range, entity))
                }
                searchRange = range.upperBound..<text.endIndex
            }
        }
        return found
    }

    /// 하이라이트 색을 다시 칠한다. 글자는 그대로 두므로 편집 중 커서가 움직이지 않는다
    static func highlight(_ text: inout AttributedString, entities: [TranscriptEntity], baseColor: Color) {
        let all = text.startIndex..<text.endIndex
        text[all].backgroundColor = nil
        text[all].foregroundColor = baseColor
        for (range, entity) in matches(in: text, entities: entities) {
            text[range].backgroundColor = entity.background
            text[range].foregroundColor = entity.foreground
        }
    }
}
