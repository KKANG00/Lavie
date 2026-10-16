//
//  EvalGrader.swift
//  LavieTests
//
//  samples.json의 expect와 결과를 비교해 항목별로 채점한다.
//

import Foundation
import SwiftData
@testable import Lavie

// MARK: - 샘플 파일

struct EvalSampleFile: Decodable { let samples: [EvalSample] }

/// "단쉐" 또는 ["단쉐", "단백질 쉐이크"] (별칭 중 하나만 맞으면 정답)
struct NameOrAliases: Decodable, Sendable {
    let names: [String]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let one = try? container.decode(String.self) { names = [one] } else { names = try container.decode([String].self) }
    }

    var label: String { names[0] }
}

struct EvalSample: Decodable, Sendable {
    struct Existing: Decodable, Sendable {
        let id, slot, time, text, place, food: String
        let people: [String]
        let userEdited: Bool
    }
    struct Song: Decodable, Sendable { let title: String; let artist: String?; let userEdited: Bool? }
    struct ExistingSummary: Decodable, Sendable { let mood: String?; let moodUserEdited: Bool?; let song: Song? }
    struct Change: Decodable, Sendable {
        struct Fields: Decodable, Sendable { let slot: String?; let place: String?; let food: String?; let people: [String]? }
        let action: String
        let target: String?
        let fields: Fields?
    }
    struct Expect: Decodable, Sendable {
        let minBlocks: Int
        let places: [NameOrAliases]
        let foods: [NameOrAliases]
        let people: [NameOrAliases]
        let song: Song?
        let weather: String?
        let moodTone: String
        let noInventedTime: Bool
        let allowedTimes: [String]
        let notBlocks: [String]?
        let changes: [Change]?
        let mustNotTouch: [String]?
    }

    let id, type, date, input: String
    let existing: [Existing]?
    let existingSummary: ExistingSummary?
    let expect: Expect

    @MainActor
    func makeEntry(in context: ModelContext) -> DayEntry {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        let entry = DayEntry(date: f.date(from: date) ?? .now)
        context.insert(entry)
        for (i, e) in (existing ?? []).enumerated() {
            entry.blocks.append(Block(
                slot: Slot(rawValue: e.slot) ?? .afternoon,
                approxMinutes: DayComposer.minutes(from: e.time),
                text: e.text,
                foodName: e.food.isEmpty ? nil : e.food,
                place: e.place.isEmpty ? nil : Place(name: e.place),
                people: e.people.map(Person.init(name:)),
                source: e.userEdited ? .user : .ai,
                order: i
            ))
        }
        if let s = existingSummary {
            if let mood = s.mood { entry.mood = DayMood(emoji: mood, source: s.moodUserEdited == true ? .user : .ai) }
            if let song = s.song { entry.song = Lavie.Song(title: song.title, artist: song.artist, source: song.userEdited == true ? .user : .ai) }
        }
        return entry
    }
}

// MARK: - 채점

/// 적용 전 블록 상태 (기존 id → 내용)
struct Snapshot {
    struct BlockState: Equatable { let slot: Slot; let time: Int?; let text: String; let place: String?; let food: String?; let people: [String] }
    let byID: [String: (uuid: UUID, state: BlockState)]

    @MainActor
    init(entry: DayEntry) {
        var map: [String: (UUID, BlockState)] = [:]
        // samples.json의 existing 순서 = order → b1, b2…
        for block in entry.blocks.sorted(by: { $0.order < $1.order }) {
            map["b\(block.order + 1)"] = (block.id, Self.state(block))
        }
        byID = map
    }

    @MainActor
    static func state(_ b: Block) -> BlockState {
        BlockState(slot: b.slot, time: b.approxMinutes, text: b.text, place: b.place?.name, food: b.foodName, people: b.people.map(\.name))
    }
}

enum EvalGrader {
    struct Grade { var passed = 0; var total = 0; var failures: [String] = [] }

    static let goodMoods: Set<String> = ["😊", "😋", "🥰", "😌", "🤩", "😄", "😁", "☺️", "😍", "🥳", "😆"]
    static let badMoods: Set<String> = ["😩", "😫", "😮‍💨", "😢", "😡", "🤒", "😔", "😞", "🥱", "😴", "😣", "😖", "😪", "😤", "🫠"]
    static let neutralMoods: Set<String> = ["😐", "🙂", "😶", "🤔"]

    @MainActor
    static func grade(sample: EvalSample, before: Snapshot, entry: DayEntry) -> Grade {
        var g = Grade()
        func check(_ ok: Bool, _ label: @autoclosure () -> String) {
            g.total += 1
            if ok { g.passed += 1 } else { g.failures.append(label()) }
        }
        let e = sample.expect
        let blocks = entry.blocks

        check(blocks.count >= e.minBlocks, "블록 \(blocks.count)개 < \(e.minBlocks)")

        // 말한 그대로 붙은 수식어("강남역 샤브올데이")는 허용: 이름을 포함하면 정답
        let places = blocks.compactMap { $0.place?.name }
        for p in e.places { check(p.names.contains { n in places.contains { $0.contains(n) } }, "장소 없음: \(p.label)") }

        let foods = blocks.compactMap(\.foodName).flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
        for f in e.foods { check(f.names.contains { n in foods.contains { $0.contains(n) } }, "음식 없음: \(f.label)") }

        let people = Set(blocks.flatMap(\.people).map(\.name))
        for p in e.people { check(p.names.contains { n in people.contains { $0.contains(n) } }, "사람 없음: \(p.label)") }

        if let song = e.song {
            check(entry.song?.title.contains(song.title) == true, "음악 틀림: \(entry.song?.displayText ?? "없음")")
        } else {
            check(entry.song == nil, "음악 지어냄: \(entry.song?.displayText ?? "")")
        }

        if let weather = e.weather {
            check(entry.weather?.condition.rawValue == weather, "날씨 틀림: \(entry.weather?.condition.rawValue ?? "없음")")
        } else {
            check(entry.weather == nil, "날씨 지어냄: \(entry.weather?.condition.label ?? "")")
        }

        if e.moodTone != "아무거나" {
            let mood = entry.mood?.emoji ?? ""
            let tone = goodMoods.contains(mood) ? "좋음" : badMoods.contains(mood) ? "나쁨" : neutralMoods.contains(mood) ? "보통" : "?"
            check(tone == e.moodTone, "기분 \(mood)(\(tone)) ≠ \(e.moodTone)")
        }

        if e.noInventedTime {
            let allowed = Set(e.allowedTimes)
            let invented = blocks.compactMap(\.timeText).filter { !allowed.contains($0) }
            check(invented.isEmpty, "시각 지어냄: \(invented.joined(separator: ","))")
        }

        for text in e.notBlocks ?? [] {
            check(!blocks.contains { $0.text.contains(text) }, "블록이면 안 됨: \(text)")
        }

        // 덧붙이기
        let byUUID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, $0) })
        let oldUUIDs = Set(before.byID.values.map(\.uuid))
        for change in e.changes ?? [] {
            switch change.action {
            case "remove":
                let gone = change.target.flatMap { before.byID[$0] }.map { byUUID[$0.uuid] == nil } ?? false
                check(gone, "삭제 안 됨: \(change.target ?? "")")
            case "update":
                guard let target = change.target, let old = before.byID[target], let block = byUUID[old.uuid] else {
                    check(false, "수정 대상 없음: \(change.target ?? "")"); continue
                }
                check(matches(block, change.fields), "수정 틀림: \(target) → \(DayContext.line(id: target, block: block))")
            case "add":
                let added = blocks.filter { !oldUUIDs.contains($0.id) }
                check(added.contains { matches($0, change.fields) }, "추가 안 됨: \(change.fields?.place ?? change.fields?.slot ?? "")")
            default: break
            }
        }
        for id in e.mustNotTouch ?? [] {
            guard let old = before.byID[id] else { continue }
            let unchanged = byUUID[old.uuid].map { Snapshot.state($0) == old.state } ?? false
            check(unchanged, "건드리면 안 됨: \(id)")
        }
        if let song = sample.existingSummary?.song, song.userEdited == true {
            check(entry.song?.title == song.title, "사용자 음악 덮어씀")
        }
        return g
    }

    @MainActor
    private static func matches(_ block: Block, _ fields: EvalSample.Change.Fields?) -> Bool {
        guard let f = fields else { return true }
        if let slot = f.slot, block.slot.rawValue != slot { return false }
        if let place = f.place, !(block.place?.name ?? "").contains(place) { return false }
        if let food = f.food, !(block.foodName ?? "").contains(food) { return false }
        if let people = f.people, !Set(people).isSubset(of: Set(block.people.map(\.name))) { return false }
        return true
    }
}
